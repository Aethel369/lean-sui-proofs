#[test_only]
module proofs::bounty_tests;

use proofs::bounty::{Self, Bounty};
use std::unit_test::assert_eq;
use sui::clock;
use sui::coin::{Self, Coin};
use sui::sui::SUI;
use sui::test_scenario;

const OWNER: address = @0xA;
const AUTHOR: address = @0xB;
const OTHER: address = @0xC;
const DEADLINE_MS: u64 = 5_000;

/// The owner creates the bounty with 1000 SUI, author posts a proof, the owner accepts: the author is paid 1000 and
/// the bounty is left with nothing.
#[test]
fun accept_pays_the_author() {
    let mut s = test_scenario::begin(OWNER);
    let reward = coin::mint_for_testing<SUI>(1000, s.ctx());
    bounty::create(reward, b"x = 8", DEADLINE_MS, clock::borrow(), s.ctx());
    s.next_tx(AUTHOR);
    {
        let mut b = s.take_shared<Bounty>();
        bounty::submit(&mut b, b"hash-1", clock::borrow(), s.ctx());
        test_scenario::return_shared(b);
    };
    s.next_tx(OWNER);
    {
        let mut b = s.take_shared<Bounty>();
        assert_eq!(bounty::submissions(&b).length(), 1);
        bounty::accept(&mut b, 0, s.ctx());
        assert_eq!(bounty::reward_amount(&b), 0);
        assert_eq!(bounty::winner(&b), option::some(AUTHOR));
        test_scenario::return_shared(b);
    };
    s.next_tx(OWNER);
    let paid = s.take_from_address<Coin<SUI>>(AUTHOR);
    assert_eq!(paid.value(), 1000);
    coin::burn_for_testing(paid);
    s.end();
}

/// After the deadline the owner takes the reward back.
#[test]
fun refund_after_the_deadline_returns_the_reward() {
    let mut s = test_scenario::begin(OWNER);
    let reward = coin::mint_for_testing<SUI>(700, s.ctx());
    bounty::create(reward, b"x = 8", DEADLINE_MS, clock::borrow(), s.ctx());
    let builder = s.ctx_builder().set_clock_timestamp(DEADLINE_MS + 1);
    s.next_with_context(builder);
    {
        let mut b = s.take_shared<Bounty>();
        bounty::refund(&mut b, clock::borrow(), s.ctx());
        assert_eq!(bounty::refunded(&b), true);
        assert_eq!(bounty::reward_amount(&b), 0);
        test_scenario::return_shared(b);
    };
    s.next_tx(OWNER);
    let back = s.take_from_address<Coin<SUI>>(OWNER);
    assert_eq!(back.value(), 700);
    coin::burn_for_testing(back);
    s.end();
}

/// Only the owner accepts: a submission's author cannot pay themselves.
#[test, expected_failure(abort_code = 4, location = proofs::bounty)]
fun accept_by_a_stranger_aborts() {
    let mut s = test_scenario::begin(OWNER);
    let reward = coin::mint_for_testing<SUI>(1000, s.ctx());
    bounty::create(reward, b"x = 8", DEADLINE_MS, clock::borrow(), s.ctx());
    s.next_tx(AUTHOR);
    {
        let mut b = s.take_shared<Bounty>();
        bounty::submit(&mut b, b"hash-1", clock::borrow(), s.ctx());
        test_scenario::return_shared(b);
    };
    s.next_tx(AUTHOR);
    let mut b = s.take_shared<Bounty>();
    bounty::accept(&mut b, 0, s.ctx());
    abort
}

/// A second accept is refused: the bounty is closed.
#[test, expected_failure(abort_code = 6, location = proofs::bounty)]
fun a_second_accept_aborts() {
    let mut s = test_scenario::begin(OWNER);
    let reward = coin::mint_for_testing<SUI>(1000, s.ctx());
    bounty::create(reward, b"x = 8", DEADLINE_MS, clock::borrow(), s.ctx());
    s.next_tx(AUTHOR);
    {
        let mut b = s.take_shared<Bounty>();
        bounty::submit(&mut b, b"hash-1", clock::borrow(), s.ctx());
        test_scenario::return_shared(b);
    };
    s.next_tx(OWNER);
    {
        let mut b = s.take_shared<Bounty>();
        bounty::accept(&mut b, 0, s.ctx());
        test_scenario::return_shared(b);
    };
    s.next_tx(OWNER);
    let mut b = s.take_shared<Bounty>();
    bounty::accept(&mut b, 0, s.ctx());
    abort
}

/// No refund before the deadline.
#[test, expected_failure(abort_code = 3, location = proofs::bounty)]
fun refund_before_the_deadline_aborts() {
    let mut s = test_scenario::begin(OWNER);
    let reward = coin::mint_for_testing<SUI>(1000, s.ctx());
    bounty::create(reward, b"x = 8", DEADLINE_MS, clock::borrow(), s.ctx());
    s.next_tx(OWNER);
    let mut b = s.take_shared<Bounty>();
    bounty::refund(&mut b, clock::borrow(), s.ctx());
    abort
}

/// No submission after the deadline.
#[test, expected_failure(abort_code = 2, location = proofs::bounty)]
fun submit_after_the_deadline_aborts() {
    let mut s = test_scenario::begin(OWNER);
    let reward = coin::mint_for_testing<SUI>(1000, s.ctx());
    bounty::create(reward, b"x = 8", DEADLINE_MS, clock::borrow(), s.ctx());
    let builder = s.ctx_builder().set_clock_timestamp(DEADLINE_MS + 1);
    s.next_with_context(builder);
    let mut b = s.take_shared<Bounty>();
    bounty::submit(&mut b, b"hash-1", clock::borrow(), s.ctx());
    abort
}

/// One submission per address.
#[test, expected_failure(abort_code = 7, location = proofs::bounty)]
fun a_second_submission_from_the_same_author_aborts() {
    let mut s = test_scenario::begin(OWNER);
    let reward = coin::mint_for_testing<SUI>(1000, s.ctx());
    bounty::create(reward, b"x = 8", DEADLINE_MS, clock::borrow(), s.ctx());
    s.next_tx(AUTHOR);
    {
        let mut b = s.take_shared<Bounty>();
        bounty::submit(&mut b, b"hash-1", clock::borrow(), s.ctx());
        bounty::submit(&mut b, b"hash-2", clock::borrow(), s.ctx());
        test_scenario::return_shared(b);
    };
    s.end();
}

/// A bounty with no reward is refused.
#[test, expected_failure(abort_code = 1, location = proofs::bounty)]
fun an_empty_reward_aborts() {
    let mut s = test_scenario::begin(OWNER);
    let reward = coin::mint_for_testing<SUI>(0, s.ctx());
    bounty::create(reward, b"x = 8", DEADLINE_MS, clock::borrow(), s.ctx());
    s.end();
}

/// The deadline must be in the future.
#[test, expected_failure(abort_code = 2, location = proofs::bounty)]
fun a_deadline_in_the_past_aborts() {
    let mut s = test_scenario::begin(OWNER);
    let reward = coin::mint_for_testing<SUI>(1000, s.ctx());
    bounty::create(reward, b"x = 8", 0, clock::borrow(), s.ctx());
    s.end();
}

/// Two authors may both post; the owner chooses whom to pay.
#[test]
fun the_owner_chooses_among_submissions() {
    let mut s = test_scenario::begin(OWNER);
    let reward = coin::mint_for_testing<SUI>(500, s.ctx());
    bounty::create(reward, b"x = 8", DEADLINE_MS, clock::borrow(), s.ctx());
    s.next_tx(AUTHOR);
    {
        let mut b = s.take_shared<Bounty>();
        bounty::submit(&mut b, b"hash-a", clock::borrow(), s.ctx());
        test_scenario::return_shared(b);
    };
    s.next_tx(OTHER);
    {
        let mut b = s.take_shared<Bounty>();
        bounty::submit(&mut b, b"hash-b", clock::borrow(), s.ctx());
        test_scenario::return_shared(b);
    };
    s.next_tx(OWNER);
    {
        let mut b = s.take_shared<Bounty>();
        assert_eq!(bounty::submissions(&b).length(), 2);
        bounty::accept(&mut b, 1, s.ctx());
        test_scenario::return_shared(b);
    };
    s.next_tx(OWNER);
    let paid = s.take_from_address<Coin<SUI>>(OTHER);
    assert_eq!(paid.value(), 500);
    coin::burn_for_testing(paid);
    s.end();
}
