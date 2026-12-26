/// A proof bounty in SUI: the owner locks a reward and states the claim; anyone may post the hash of a proof before
/// the deadline; the owner accepts one submission (paying the author) or, after the deadline, refunds the reward.
/// The reward is a `Balance<SUI>` held by the shared `Bounty`, so the money cannot leave except through `accept` or
/// `refund`, each of which empties the balance into a coin and transfers that coin.
module proofs::bounty;

use sui::balance::Balance;
use sui::clock::Clock;
use sui::coin::{Self, Coin};
use sui::event;
use sui::sui::SUI;

/// The claim being priced, as a hash the bounty fixes at creation and never changes.
public struct Bounty has key {
    id: UID,
    owner: address,
    statement: vector<u8>,
    deadline_ms: u64,
    reward: Balance<SUI>,
    submissions: vector<Submission>,
    winner: Option<address>,
    refunded: bool,
}

/// One posted proof: who sent it and the hash of what they sent.
public struct Submission has copy, drop, store {
    author: address,
    proof_hash: vector<u8>,
}

public struct BountyCreated has copy, drop {
    bounty_id: ID,
    owner: address,
    amount: u64,
    deadline_ms: u64,
}

public struct SubmissionPosted has copy, drop {
    bounty_id: ID,
    author: address,
    index: u64,
}

public struct BountyClosed has copy, drop {
    bounty_id: ID,
    to: address,
    amount: u64,
    accepted: bool,
}

const EEmptyReward: u64 = 1;
const EDeadlinePassed: u64 = 2;
const EDeadlineNotPassed: u64 = 3;
const ENotOwner: u64 = 4;
const EBadIndex: u64 = 5;
const EBountyClosed: u64 = 6;
const EAlreadySubmitted: u64 = 7;
const EEmptyProof: u64 = 8;

// ------------------------------------------------------------------ errors' guards

public fun create(
    reward: Coin<SUI>,
    statement: vector<u8>,
    deadline_ms: u64,
    clock: &Clock,
    ctx: &mut TxContext,
) {
    let amount = reward.value();
    assert!(amount > 0, EEmptyReward);
    assert!(deadline_ms > clock.timestamp_ms(), EDeadlinePassed);
    let owner = ctx.sender();
    let bounty = Bounty {
        id: object::new(ctx),
        owner,
        statement,
        deadline_ms,
        reward: reward.into_balance(),
        submissions: vector[],
        winner: option::none(),
        refunded: false,
    };
    let bounty_id = object::id(&bounty);
    event::emit(BountyCreated { bounty_id, owner, amount, deadline_ms });
    transfer::share_object(bounty);
}

/// Post the hash of a proof. Only before the deadline, only while the bounty is open, once per address.
public fun submit(bounty: &mut Bounty, proof_hash: vector<u8>, clock: &Clock, ctx: &TxContext) {
    assert!(bounty.winner.is_none() && !bounty.refunded, EBountyClosed);
    assert!(clock.timestamp_ms() <= bounty.deadline_ms, EDeadlinePassed);
    assert!(proof_hash.length() > 0, EEmptyProof);
    let author = ctx.sender();
    assert!(!has_submitted(bounty, author), EAlreadySubmitted);
    let index = bounty.submissions.length();
    bounty.submissions.push_back(Submission { author, proof_hash });
    event::emit(SubmissionPosted { bounty_id: object::id(bounty), author, index });
}

/// The owner accepts submission `index`: the whole reward goes to its author and the bounty is closed.
public fun accept(bounty: &mut Bounty, index: u64, ctx: &mut TxContext) {
    assert_open_and_owner(bounty, ctx);
    assert!(index < bounty.submissions.length(), EBadIndex);
    let to = bounty.submissions[index].author;
    let amount = pay_out(bounty, to, ctx);
    bounty.winner = option::some(to);
    event::emit(BountyClosed { bounty_id: object::id(bounty), to, amount, accepted: true });
}

/// The owner takes the reward back, after the deadline and while the bounty is still open.
public fun refund(bounty: &mut Bounty, clock: &Clock, ctx: &mut TxContext) {
    assert_open_and_owner(bounty, ctx);
    assert!(clock.timestamp_ms() > bounty.deadline_ms, EDeadlineNotPassed);
    let to = bounty.owner;
    let amount = pay_out(bounty, to, ctx);
    bounty.refunded = true;
    event::emit(BountyClosed { bounty_id: object::id(bounty), to, amount, accepted: false });
}

// ------------------------------------------------------------------ views

public fun owner(bounty: &Bounty): address { bounty.owner }
public fun statement(bounty: &Bounty): vector<u8> { bounty.statement }
public fun deadline_ms(bounty: &Bounty): u64 { bounty.deadline_ms }
public fun reward_amount(bounty: &Bounty): u64 { bounty.reward.value() }
public fun submissions(bounty: &Bounty): vector<Submission> { bounty.submissions }
public fun winner(bounty: &Bounty): Option<address> { bounty.winner }
public fun refunded(bounty: &Bounty): bool { bounty.refunded }
public fun submission_author(s: &Submission): address { s.author }
public fun submission_hash(s: &Submission): vector<u8> { s.proof_hash }

// ------------------------------------------------------------------ helpers

fun has_submitted(bounty: &Bounty, author: address): bool {
    let mut i = 0;
    let n = bounty.submissions.length();
    while (i < n) {
        if (bounty.submissions[i].author == author) return true;
        i = i + 1;
    };
    false
}

fun assert_open_and_owner(bounty: &Bounty, ctx: &TxContext) {
    assert!(ctx.sender() == bounty.owner, ENotOwner);
    assert!(bounty.winner.is_none() && !bounty.refunded, EBountyClosed);
}

/// Move the whole reward to `to`. The balance is emptied: after this the bounty holds zero.
fun pay_out(bounty: &mut Bounty, to: address, ctx: &mut TxContext): u64 {
    let amount = bounty.reward.value();
    let coin = coin::take(&mut bounty.reward, amount, ctx);
    transfer::public_transfer(coin, to);
    amount
}
