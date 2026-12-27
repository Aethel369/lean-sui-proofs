# Refinement of `proofs::bounty::accept`

`Program.lean` proves the refinement of `accept` at the level of its semantics: `Program.accept` is the Move code
of `accept` read operation by operation and `accept_post`, `accept_not_owner`, `accept_closed`, `accept_bad_index`,
`accept_twice`, `accept_money` state its effect, its abort codes and its refusals.

This file records what is left to tie that to the compiled bytecode (the `Spec.RefinesModule` style proof of
`lean-sui-kit`), with the exact instruction inventory of the module as compiled by sui 1.86.1
(`sui move build --disassemble`; `Move/build/proofs/disassembly/bounty.mvb`).

## The three functions, as compiled

`accept(bounty: &mut Bounty, index: u64, ctx: &mut TxContext)` — 44 instructions:

    CopyLoc FreezeRef CopyLoc FreezeRef Call[assert_open_and_owner]
    CopyLoc CopyLoc ImmBorrowField(submissions) VecLen(25) Lt BrFalse Branch
    MoveLoc Pop MoveLoc Pop LdConst(5) Abort
    CopyLoc ImmBorrowField(submissions) MoveLoc VecImmBorrow(25) ImmBorrowField(author) ReadRef StLoc
    CopyLoc CopyLoc MoveLoc Call[pay_out] StLoc
    CopyLoc Call[option::some] CopyLoc MutBorrowField(winner) WriteRef
    MoveLoc FreezeRef Call[object::id] MoveLoc MoveLoc LdTrue Pack(BountyClosed) Call[event::emit] Ret

`assert_open_and_owner(bounty: &Bounty, ctx: &TxContext)` — 32 instructions:

    MoveLoc Call[tx_context::sender] CopyLoc ImmBorrowField(owner) ReadRef Eq BrFalse Branch
    MoveLoc Pop LdConst(4) Abort
    CopyLoc ImmBorrowField(winner) Call[option::is_none] BrFalse
    MoveLoc ImmBorrowField(refunded) ReadRef Not StLoc Branch
    MoveLoc Pop LdFalse StLoc
    MoveLoc BrFalse Branch LdConst(6) Abort Ret

`pay_out(bounty: &mut Bounty, to: address, ctx: &mut TxContext): u64` — 13 instructions:

    CopyLoc ImmBorrowField(reward) Call[balance::value] StLoc
    MoveLoc MutBorrowField(reward) CopyLoc MoveLoc Call[coin::take] MoveLoc
    Call[transfer::public_transfer] MoveLoc Ret

## Opcodes the machine `Spec.exec` does not have yet

From the three bodies above, in the order a proof would need them:

| opcode | what its rule needs |
|---|---|
| `Call` to a local function (`assert_open_and_owner`, `pay_out`, recursion-free) | frames: locals base, return pc, return types; `ret` restores the caller's frame |
| `Call` to another module (`tx_context::sender`, `option::is_none`, `option::some`, `balance::value`, `coin::take`, `transfer::public_transfer`, `object::id`, `event::emit`) | the kit's `HasModuleSpec` idea: each callee with its `ModuleSpec`, `coin::take` moving `Balance<SUI>` into `Coin<SUI>`, `public_transfer` changing an owner |
| `BrFalse`, `Branch` | relative jumps, with `pc` bounds |
| `Lt`, `Eq`, `Not` | `u64`/`address`/`bool` comparisons and boolean ops (operand kind `bool`) |
| `LdConst`, `LdFalse`, `LdTrue`, `LdU64`, `Pop`, `StLoc` | constants/boolean literals (already have `ldU64`, `pop`, `stLoc`) |
| `Abort` with a code from a constant pool | `Err.moveAbort code` (the machine has `Err.moveAbort`; the code is a `LdConst` + `Abort`) |
| `VecLen`, `VecImmBorrow` | `vector<Submission>` as a heap value: length and element reference |
| `Pack` | struct values: `Submission`, `BountyClosed` |
| `FreezeRef` | turning `&mut T` into `&T` (read-only reference) |
| `MutBorrowField`/`ImmBorrowField` on struct fields | typed fields: `Option<address>`, `vector<Submission>`, `Balance<SUI>`, `address`, `bool`; the proof index is not a `u64` field index as in `Kit.moveCallFieldAdd` |
| `ReadRef`/`WriteRef` on those fields | values of `Option<address>`, `Balance<SUI>`, `vector<...>`, `bool`, `address`, not only `u64` |
| `Call` with type arguments (`<address>`, `<SUI>`) | instantiation of the callee's spec at a type |

## State the machine has to carry

`Kit`'s `Obj` has `Data = coin ty balance | struct ty (fields : List UInt64)`. `Bounty` needs:

* `reward : Balance<SUI>` — a struct whose single field is the `u64` balance (`pay_out` reads it with
  `balance::value` and takes from it with `coin::take`);
* `winner : Option<address>` — a two-constructor enum (`option::is_none`, `option::some`, `WriteRef` of a struct);
* `submissions : vector<Submission>` — a vector of structs with an `address` and a `vector<u8>`;
* `owner : address`, `refunded : bool`, `statement : vector<u8>`, `deadlineMs : u64`;
* `id : UID` (only `object::id` reads it, for the event).

and the block's `TxContext` (bounded by `ctx`): `sender` is what `assert_open_and_owner` compares and what
`coin::take` needs to create the coin.

`Program.Bounty` in `Program.lean` is that state with the two kinds of values `accept` compiles to arithmetic on:
`reward : Nat`, `winner : Option Address`, `submissions : List Submission`, `refunded : Bool`. `accept_post` is
the statement a bytecode-level `RefinesModule` for `accept` must end in; `accept_not_owner` / `accept_closed` /
`accept_bad_index` fix the three abort codes (4, 6, 5) that the `Abort` instructions carry, and `accept_twice`
is the "called twice" property the `a_second_accept_aborts` Move test checks on the bytecode.

## Order to close it

1. In `lean-sui-kit`: extend `Spec.Ins`/`Spec.exec` with `sub`, `mul`, `lt`, `eq`, `not`, `ldTrue`, `ldFalse`,
   `brFalse`, `branch`, `abort` (straight-line control flow, no frames) and prove a program that uses them
   (started: `subProgram`, a `u64` subtraction with the underflow abort).
2. `Call` to local functions: frames, `ret`.
3. Typed fields in the machine: `bool`, `address`, `Option`, `vector`, `Balance`, and `FreezeRef`.
4. `HasModuleSpec`-style hypotheses for `coin::take`, `transfer::public_transfer`, `option::*`, `balance::value`,
   `object::id`, `event::emit`, `tx_context::sender`.
5. `checkBounty` in `Spec/Decode.lean` (as `checkAdd` is) so that the instruction list the proof is about is the
   one the compiler produced, and a `RefinesModule`-style statement for `accept` ending in `Program.accept_post`.
