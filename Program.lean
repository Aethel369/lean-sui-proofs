import Kit

/-!
# Proof bounties on Sui

`Move/sources/bounty.move` is the Move package (`proofs::bounty`): the owner locks a reward in a shared `Bounty`
object, anyone may post the hash of a proof before the deadline, the owner accepts one submission (the whole
`Balance<SUI>` becomes a `Coin<SUI>` for that author) or refunds after the deadline.

## What is proved here

* `rewardCoin_ok`: the `SplitCoins` that funds a bounty takes exactly the reward from the gas coin and creates or
  destroys no money (`Kit`).
* **`accept`** (the refinement of `proofs::bounty::accept`): `accept` below is the Move code of `accept` read
  step for step — `assert_open_and_owner` (owner, then open), the `index < submissions.length()` check, the author
  of the submission, the payout and the state change. `accept_post` gives the state after a successful accept
  (the reward is emptied, the winner is the submission's author, nothing else in the `Bounty` changed),
  `accept_not_owner` / `accept_closed` / `accept_bad_index` give the exact abort codes of each refusal
  (4, 6, 5 as in `bounty.move`), `accept_twice` says a second accept aborts 6, and `accept_money` says the amount
  is exactly what the object's balance held.

The bytecode of `accept` is 44 instructions with calls (`assert_open_and_owner`, `pay_out`, `coin::take`,
`transfer::public_transfer`, `option::some`, `object::id`, `event::emit`), `VecLen`/`VecImmBorrow`, `Pack`,
`Abort`, `BrFalse`/`Branch`, `Lt` and nested field borrows (`Option<address>`, `vector<Submission>`,
`Balance<SUI>`). `Spec.exec` of `lean-sui-kit` models only the straight-line subset of `counter::add`; the list of
what the bytecode-level refinement of `accept` needs is in `REFINEMENT.md`.
-/

namespace Program

open Kit

/-- Coin type of the reward in this package. -/
def suiTy : String := "0x2::sui::SUI"

/-- `SplitCoins` of the bounty reward off the gas coin: the block's first command. Returns the new coin's id. -/
def rewardCoin (gasCoin : ObjectId) (reward : UInt64) : PTBM ObjectId := do
  let outs ← splitCoin gasCoin [reward]
  match outs with
  | [c] => return c
  | _ => PTBM.fail .unexpectedSplitResult

/-- The coin that pays a bounty's reward: it holds exactly `reward`, the gas coin keeps the rest, and no coin of
any type is created or destroyed. -/
theorem rewardCoin_ok {gasCoin c : ObjectId} {reward : UInt64} {s s' : PTBState}
    (hwf : s.WF) (h : rewardCoin gasCoin reward s = .ok c s') :
    ∃ b b', balanceOf gasCoin s = some b ∧ balanceOf gasCoin s' = some b' ∧
      b'.toNat + reward.toNat = b.toNat ∧ balanceOf c s' = some reward ∧
      (∀ t, supply t s' = supply t s) := by
  unfold rewardCoin at h
  obtain ⟨outs, s1, h1, h2⟩ := Kit.PTBM.bind_ok h
  obtain ⟨b, b', hb, hb', hsum, hmap, _, _, _, _, hsup⟩ := Kit.splitCoin_ok hwf h1
  cases outs with
  | nil => simp at h2
  | cons x t =>
    cases t with
    | nil =>
      simp only [Pure.pure] at h2
      cases h2
      refine ⟨b, b', hb, hb', ?_, ?_, hsup⟩
      · simpa [Kit.sumAmounts] using hsum
      · simpa using hmap
    | cons y t' => simp at h2

/-! ## `accept`

The Move code (`Move/sources/bounty.move`):

```
public fun accept(bounty: &mut Bounty, index: u64, ctx: &mut TxContext) {
    assert_open_and_owner(bounty, ctx);          // sender == owner (4), then open (6)
    assert!(index < bounty.submissions.length(), EBadIndex);   // 5
    let to = bounty.submissions[index].author;
    let amount = pay_out(bounty, to, ctx);       // coin::take(whole balance), public_transfer to `to`
    bounty.winner = option::some(to);
    event::emit(BountyClosed { .., amount, accepted: true });
}
```
-/

/-- One posted proof: the Move `Submission`. -/
structure Submission where
  author : Address
  proofHash : List UInt8
  deriving Repr, DecidableEq, Inhabited

/-- The fields of a `Bounty` that `accept` reads or writes (everything except `id : UID`). -/
structure Bounty where
  owner : Address
  statement : List UInt8
  deadlineMs : Nat
  reward : Nat
  submissions : List Submission
  winner : Option Address
  refunded : Bool
  deriving Repr, DecidableEq, Inhabited

/-- `assert_open_and_owner`: the caller is the owner (abort 4 = `ENotOwner`), then the bounty is open
(abort 6 = `EBountyClosed`). The order is the Move code's: a stranger on a closed bounty gets 4. -/
def Bounty.guards (b : Bounty) (caller : Address) : Except UInt64 Unit :=
  if caller ≠ b.owner then .error 4
  else if b.winner.isSome || b.refunded then .error 6
  else .ok ()

/-- The `pay_out` plus state change of `accept`, once the guards have passed and `index` is in range. -/
def Bounty.payOut (b : Bounty) (sub : Submission) : Bounty × Address × Nat :=
  ({ b with reward := 0, winner := some sub.author }, sub.author, b.reward)

/-- `accept`: the guards, the index check (abort 5 = `EBadIndex`), the author of the submission, the payout
(`pay_out` empties the reward and transfers it to that author; here the amount that leaves the `Balance<SUI>`) and
the state change (`winner := some author`, reward zero). -/
def accept (b : Bounty) (caller : Address) (index : Nat) :
    Except UInt64 (Bounty × Address × Nat) :=
  match b.guards caller with
  | .error e => .error e
  | .ok () =>
    match b.submissions[index]? with
    | none => .error 5
    | some sub => .ok (b.payOut sub)

/-- A successful `assert_open_and_owner` means the caller is the owner and the bounty is open. -/
theorem guards_ok {b : Bounty} {caller : Address} (h : b.guards caller = .ok ()) :
    caller = b.owner ∧ ¬ (b.winner.isSome = true ∨ b.refunded = true) := by
  unfold Bounty.guards at h
  split at h
  · cases h
  · rename_i hne
    split at h
    · cases h
    · rename_i hclosed
      refine ⟨by simpa using hne, ?_⟩
      simpa using hclosed

/-- The guards failing on a stranger: abort 4 (`ENotOwner`). -/
theorem guards_stranger {b : Bounty} {caller : Address} (h : caller ≠ b.owner) :
    b.guards caller = .error 4 := by
  simp [Bounty.guards, h]

/-- The guards failing on a closed bounty for its owner: abort 6 (`EBountyClosed`). -/
theorem guards_closed {b : Bounty} {caller : Address} (hown : caller = b.owner)
    (hclosed : b.winner.isSome = true ∨ b.refunded = true) :
    b.guards caller = .error 6 := by
  simp [Bounty.guards, hown, hclosed]

/-- **The refinement of `accept`.** On success: the caller was the owner, the bounty was open, `index` names a
submission whose author `to` is paid, the reward is emptied, the winner is set, and every other field of the
`Bounty` is unchanged. -/
theorem accept_post {b b' : Bounty} {caller : Address} {index : Nat} {to : Address} {amount : Nat}
    (h : accept b caller index = .ok (b', to, amount)) :
    caller = b.owner ∧ (b.winner.isNone = true ∧ b.refunded = false) ∧
      (∃ s, b.submissions[index]? = some s ∧ s.author = to) ∧
      amount = b.reward ∧ b'.reward = 0 ∧ b'.winner = some to ∧
      b'.owner = b.owner ∧ b'.statement = b.statement ∧ b'.deadlineMs = b.deadlineMs ∧
      b'.submissions = b.submissions ∧ b'.refunded = b.refunded := by
  by_cases hown : caller = b.owner
  · by_cases hclosed : b.winner.isSome = true ∨ b.refunded = true
    · have hg := guards_closed hown hclosed
      unfold accept at h; rw [hg] at h; cases h
    · have hopen : ¬ ((b.winner.isSome || b.refunded) = true) := by
        intro hc; exact hclosed (by simpa using hc)
      have hg : b.guards caller = .ok () := by
        simp [Bounty.guards, hown, hopen]
      unfold accept at h; rw [hg] at h
      dsimp only at h
      split at h
      · cases h
      · rename_i sub hsub
        injection h with h1
        injection h1 with hb hrest
        injection hrest with hto hamt
        cases hb; cases hto; cases hamt
        have hwin_none : b.winner.isNone = true := by
          cases hw : b.winner with
          | none => rfl
          | some a => exact absurd (Or.inl (by rw [hw]; rfl)) hclosed
        have href : b.refunded = false := by
          cases hr : b.refunded with
          | false => rfl
          | true => exact absurd (Or.inr hr) hclosed
        refine ⟨hown, ⟨hwin_none, href⟩, ⟨sub, hsub, rfl⟩, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩
  · have hg := guards_stranger (b := b) (caller := caller) hown
    unfold accept at h; rw [hg] at h; cases h

/-- A caller that is not the owner aborts with 4 (`ENotOwner`), even on a closed bounty. -/
theorem accept_not_owner {b : Bounty} {caller : Address} {index : Nat} (h : caller ≠ b.owner) :
    accept b caller index = .error 4 := by
  simp [accept, Bounty.guards, h]

/-- A closed bounty (winner set or refunded) refuses the owner with 6 (`EBountyClosed`). -/
theorem accept_closed {b : Bounty} {caller : Address} {index : Nat} (hown : caller = b.owner)
    (hclosed : b.winner.isSome = true ∨ b.refunded = true) :
    accept b caller index = .error 6 := by
  simp [accept, Bounty.guards, hown, hclosed]

/-- An open bounty whose owner accepts an index past the submissions aborts with 5 (`EBadIndex`). -/
theorem accept_bad_index {b : Bounty} {caller : Address} {index : Nat} (hown : caller = b.owner)
    (hopen : ¬ (b.winner.isSome = true ∨ b.refunded = true)) (hbad : b.submissions[index]? = none) :
    accept b caller index = .error 5 := by
  simp [accept, Bounty.guards, hown, hopen, hbad]

/-- A successful accept closes the bounty: a second accept aborts with 6. -/
theorem accept_twice {b b' : Bounty} {caller : Address} {index : Nat} {to : Address} {amount : Nat}
    (h : accept b caller index = .ok (b', to, amount)) :
    accept b' caller index = .error 6 := by
  obtain ⟨hown, _, _, _, _, hwin, howner, _⟩ := accept_post h
  have hown' : caller = b'.owner := by rw [howner]; exact hown
  exact accept_closed hown' (by rw [hwin]; exact Or.inl rfl)

/-- The amount paid is exactly the balance the `Bounty` held and the balance is emptied by `pay_out`: the money
that leaves the object is the reward and only it. -/
theorem accept_money {b b' : Bounty} {caller : Address} {index : Nat} {to : Address} {amount : Nat}
    (h : accept b caller index = .ok (b', to, amount)) :
    amount = b.reward ∧ b'.reward = 0 ∧ b'.reward + amount = b.reward := by
  obtain ⟨_, _, _, hamt, hzero, _⟩ := accept_post h
  exact ⟨hamt, hzero, by omega⟩

end Program
