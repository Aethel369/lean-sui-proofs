# lean-sui-proofs

A proof market on Sui: a bounty escrow in SUI, a list of submissions, accept and refund.

```
Move/sources/bounty.move   proofs::bounty: Bounty (shared), Submission, create / submit / accept / refund
Move/tests/bounty_tests.move   10 Move unit tests
Program.lean               the PTB (lean-sui-kit) and the Lean theorem about the reward coin
Proof/Axioms.lean          #print axioms of the theorem
```

## The program (`proofs::bounty`)

The owner locks a reward as a `Balance<SUI>` inside a shared `Bounty` object together with the statement (a
`vector<u8>` hash), the deadline and an empty list of submissions.

- `create(reward: Coin<SUI>, statement, deadline_ms, clock, ctx)`: reward must be positive and the deadline in the
  future; shares the `Bounty`; emits `BountyCreated`.
- `submit(bounty, proof_hash, clock, ctx)`: anyone, before or at the deadline, while the bounty is open, once per
  address; emits `SubmissionPosted`.
- `accept(bounty, index, ctx)`: the owner only, bounty open; empties the reward into a `Coin<SUI>` of that
  submission's author; closes the bounty; emits `BountyClosed`.
- `refund(bounty, clock, ctx)`: the owner only, bounty open, after the deadline; empties the reward back to the
  owner; closes the bounty; emits `BountyClosed`.

`accept` and `refund` both go through `pay_out`, which takes the whole balance and transfers it; with the bounty
closed no second path can reach the balance.

## Tests

```
export SUI_CONFIG_DIR=<a dir with an empty sui.keystore and a client.yaml>   # so a build never creates a wallet
sui move test --path Move
```

10 of 10 pass: accept pays the author 1000, refund after the deadline returns 700, a stranger cannot accept (abort
4), a second accept aborts (6), refund before the deadline aborts (3), submit after the deadline aborts (2), a
second submission from one address aborts (7), an empty reward aborts (1), a deadline in the past aborts (2), and
the owner chooses among two submissions.

## Lean

`Program.lean` builds against [`lean-sui-kit` v0.1.0](https://github.com/Aethel369/lean-sui-kit):

```
lake update && lake build
lake env lean Proof/Axioms.lean
```

`Program.rewardCoin_ok` proves what the kit models today of the block's first command (`SplitCoins` of the
reward): the new coin holds exactly the reward, the gas coin keeps the rest, and the block mints and burns no
coins. The `MoveCall` commands of `bounty` (`create`, `submit`, `accept`, `refund`) move the reward between an
input coin and a `Balance<SUI>` inside a shared object; proving them needs `Balance<SUI>` as a typed field in
`Kit` and a `RefinesModule` proof over the opcodes of `coin::take`, which the roadmap lists.

## License

MIT.
