import Kit

/-!
# Proof bounties on Sui

`Move/sources/bounty.move` is the Move package (`proofs::bounty`): the owner locks a reward in a shared `Bounty`
object, anyone may post the hash of a proof before the deadline, the owner accepts one submission (the whole
`Balance<SUI>` becomes a `Coin<SUI>` for that author) or refunds after the deadline.

This file is the block that calls it, as far as `Kit` models objects today: the native coin commands of the PTB.
`Kit` proves that a `SplitCoins` of one amount gives the new coin exactly that amount and leaves the rest in the
source coin, and that the block creates and destroys no money (`Kit.supply`). The `MoveCall` commands of `bounty`
(`create`, `submit`, `accept`, `refund`) move the reward between an input coin and the `Balance<SUI>` inside a
shared object; modelling that needs `Balance<SUI>`/`Coin<SUI>` as a typed field in `Kit` and a `RefinesModule`
proof for an opcode set that includes `coin::take` — see `ROADMAP.md` of lean-sui.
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

end Program
