# Dave consensus

`DaveConsensus` settles an application through tournaments.
It partitions the application's inputs into epochs,
starts one PRT root tournament for each sealed epoch,
and turns the result of that tournament into the application's settled outputs Merkle root.
`DaveAppFactory` deploys an application together with its `DaveConsensus`.
Both live under `src/consensus/dave`, and the tournament contracts come from the PRT dependency.

The mechanism is documented where it is implemented, and is not repeated here:

- epochs, staging, sentries and acceptance, in the NatSpec of `IDaveConsensus`;
- the deployment of a pair and the prediction of its addresses, in the NatSpec of `IDaveAppFactory`;
- the guardian and foreclosure, in the NatSpec of `IApplication`;
- the tournament, in the documents of the PRT dependency
  (`docs/dispute-game.md` there, which the installed dependency carries at the version in use).

This document states what the code cannot say on its own:
what settlement rests on, what a change must therefore keep true, and what is not claimed.
The code is the source of truth.

## What settlement rests on

Under the assumptions of the tournament (PRT's `docs/dispute-game.md`, "Security statement and assumptions"),
one honest validator that lands its transactions in time makes the correct commitment win the root tournament.
`DaveConsensus` adds nothing to that argument and must take nothing from it.
A change that touches one of the points below has to keep it true, or argue this section again.

- The staged machine state hash comes only from the `ROOT_WINNER` standing of the tournament this contract instantiated,
  and the staged outputs Merkle root is proven against that state, at a fixed position (`LibMachineValidityProof`).
  A root tournament that finished without a winner stages nothing.
- A staged result can be accepted once the claim staging period has elapsed,
  or sooner, once there is at least one sentry and every sentry has claimed the staged hash.
  A sentry claim is only counted.
  It cannot change what is staged, and it cannot stop an acceptance:
  after the period, acceptance proceeds whatever was claimed.
- Unanimous agreement settles immediately, as early as the block of the staging
  (`testUnanimousSentriesSettleInTheStagingBlock` in `test/consensus/dave/DaveConsensusLifecycle.t.sol`).
  With the wait goes the guardian's time to react, by a trade made on purpose
  (see [below](#why-unanimous-sentries-skip-the-wait)).
  So, where there are sentries, the guardian can stop a wrong result of the tournament
  only while at least one sentry does not claim it.
  Sentry agreement is not evidence that a result is correct.
  The same reliance extends to the sentry manager,
  who can put a sentry of its choosing in every slot that has not claimed in the epoch.
- Staging and acceptance are permissionless.
  Settlement needs some caller with a reason to send them, such as a validator.
  It does not need the sentry manager, whose key only sentry rotation depends on.
- Staging and acceptance move no value and never call the tournament's bond recovery (`tryRecoveringBond`),
  so no code of a bond's recipient runs inside a settlement transaction.
  Recovering a bond is a separate call on the tournament.

What the tournament cannot settle, or may have settled wrongly, is left to the application's guardian:
a root tournament that finished without a winner,
an epoch whose machine ended in a terminal state (see [below](#an-epoch-that-cannot-be-staged)),
and a result decided outside the tournament's assumptions, such as censorship beyond the budget its clocks were sized for.
The claim staging period is the guardian's time to react, and its deadline is acceptance:
foreclosure stops a staged result from being accepted, and does not undo an accepted one.

Two things are assumed and not checked:
the integrity of the `InputBox` that `DaveAppFactory` was deployed with,
and the configuration of its tournament factory.

### Why unanimous sentries skip the wait

A wait that always runs adds its whole length to every settlement, disputed or not.
An undisputed root tournament already takes its whole allowance to finish,
because it closes only when the allowance ends (PRT's `docs/dispute-game.md`, "Tournament completion and result").
A claim staging period of the order of that allowance
would about double the time an epoch takes to settle when nobody disputes it.
Sentries are what spares an application that cost.

What they give up is the guardian's window, in one case only:
a wrong result of the tournament is accepted without the wait only if every sentry slot claims it.
That takes two failures together.
The tournament must have produced a wrong result,
through a defect in PRT or a result reached outside its assumptions, as when no honest validator joins in time.
And every slot must claim that very result:
every sentry compromised at once, or the sentry manager, for the slots that have not claimed.
A sentry that has merely stopped leaves the wait in place,
for as long as its slot is not rotated to an address that claims the result.
One that claims anything else leaves it in place for the whole epoch, since no rotation takes a claim back.

The trade weakens, and is worth arguing again, in three cases.
One is sentries that share an implementation or an operator,
since their failing together is then one failure and not several.
Another is a sentry manager key that is easier to take than the sentries together,
since it can fill every slot that has not claimed.
The last is a claim staging period that is short against the tournament's allowance,
since skipping it then saves little.

## Epochs

What follows is what a reader of `IDaveConsensus` would not learn from it.

- In the transaction that seals an epoch, the tournament factory logs `TournamentCreated` for the new root tournament
  before the consensus logs `EpochSealed` (`test/consensus/dave/DaveAppFactory.t.sol` pins the order).
- The input bounds of an epoch are sampled from the `InputBox` when the epoch is sealed.
  An epoch therefore has no duration of its own: its length follows how often epochs settle.
- The cap of 2^24 inputs per epoch (`MAX_INPUTS_PER_EPOCH`) is not this contract's to choose.
  PRT counts 2^24 inputs per epoch among the spans of its coordinates,
  and relies on the consensus contract to enforce it (`docs/dimensioning.md` there, "The rule").
  The cap is also part of the interface with validators, which have to split pending inputs where the contract will.
- A sentry may claim from the seal on, before any result is staged.

### Under foreclosure

The four entry points that change state (stage, sentry claim, accept, sentry rotation) revert once the application is foreclosed.
Foreclosure freezes the epoch where it stands:
a staged result is never accepted, the lower bound never advances,
and `wasInputFinalized` keeps reporting the inputs of the frozen epoch as not finalized.
That is the signal `Application.issueRefund` reads,
while withdrawals fall back to the last finalized machine state (the template, if no epoch was accepted).
The freeze is the intended terminal state, not value left stranded.
The tournament knows nothing of foreclosure, so dispute moves and bond recovery continue.

### An epoch that cannot be staged

Staging requires the post-epoch machine to be waiting for its next input:
a manual yield whose reason is `RX_ACCEPTED`, with the Y flag set (`LibMachineValidityProof`).
The outputs Merkle root that settles is the one the machine wrote at the start of its TX buffer.
The contract does not recompute it from the outputs.

An application that halts, runs out of cycles, or yields with an exception ends its epoch in a state no such proof accepts.
That epoch can never be staged, and the application moves on only through foreclosure.
A validator must still defend the true state in the root tournament:
an undefended root would let a fabricated claim, one that can be staged, win unopposed or by timeout.

## What else a change must keep true

- `provideMerkleRootOfInput` checks the bytes it is given against the hash in the `InputBox`,
  and returns the zero hash for an index past the end of the epoch.
  Every builder of commitments follows the same rule (PRT's `docs/computation-hash.md`, "The leaf sequence"),
  so changing it puts every validator out of step with the contract.
  The position of an input (the lower bound plus the index) must stay a checked sum:
  a wrapped position would bind an input of a settled epoch.
- The same call runs inside a PRT leaf proof,
  which PRT sized for an input of at most `LeafProofEnvelope.INPUT_BYTES`
  and for a provider call of at most `LeafProofEnvelope.PROVIDER_GAS`.
  PRT leaves the check to the project that owns the provider.
  `test/consensus/dave/DaveConsensusProviderGas.t.sol` is that check:
  the `InputBox` admits no larger input, and the call on the largest one costs no more.
  PRT's refund for a leaf proof was sized for both:
  with a larger input or a costlier provider call, proving a leaf can cost its sender more than PRT refunds.
  PRT's safety statement also assumes the first, since a leaf proof has to fit one transaction.
  A failure is to be settled with PRT (a cheaper provider, a smaller input limit, or a larger refund there),
  and not by raising a number here.
- `LibMachineValidityProof` and PRT's state transition must read the same machine.
  This project resolves the machine step through the PRT dependency for that reason (see the remappings in `foundry.toml`),
  so the two cannot be bumped apart.
  A change of the PRT dependency is therefore a change of the machine step for the whole project,
  the libraries of the other consensus contracts included.
- The ABI, the events, the error selectors and the interfaces `supportsInterface` answers for
  (`IDaveConsensus`, `IDataProvider`, `IOutputsMerkleRootValidator`, `IERC165`)
  are what deployed tournaments, applications and validators were built against.
  Removing or altering any of them is a compatibility break, to be named as one.
- The address of an application binds its template, its withdrawal configuration and every setting of its consensus,
  and `ApplicationFactory` reserves that address for `DaveAppFactory`.
  Both halves are needed:
  without the reservation anyone could occupy the address through `ApplicationFactory`,
  and without the bound salt `newDaveApp` itself could deploy there under other consensus settings.

## Tests

The tests are under `test/consensus/dave`.
What their names and comments do not say:

- `DaveConsensusLifecycle.t.sol` is the model of settlement.
  Its handler composes the real contracts, keeps its own record of what the consensus should hold,
  and after each step compares with that record every view of the consensus whose answer can change.
  When changing the staging, sentry or settlement logic, change the model with it and add a directed schedule.
  A model that still passes unchanged is a sign that the change is not exercised.
- The model computes the input bounds of an epoch with the contract's own formula, so it cannot catch an error in that formula.
  What holds the bounds is the check, after every step, that a sealed epoch holds at most 2^24 inputs
  and does not reach past the `InputBox` count at its sealing, together with the exact values in the directed schedules
  and in `DaveConsensusCapacity.t.sol`.
- The model drives a dispute only as far as a root result needs, and never calls the state transition.
  The dispute is tested in PRT.
- What ties the consensus to the machine is the Merkle root it gives PRT for an input.
  `DaveConsensusInputRoot.t.sol` holds that root to the one of PRT's reference provider,
  which PRT's own tests hold to the Cartesi Machine emulator.
- In the Dave repository, an audit recorded 55 single-statement mutants of `DaveConsensus.sol`
  (`docs/reviews/2026-11-10-contracts-audit/REVIEW.md` in the PRT dependency, which is that repository).
  The model and the error path tests failed on 52 of them,
  and the other tests that came with the contract on the three left
  (ERC-165, the sentries the constructor is given, the application address).
  The mutants were not run again here, where the contract and those tests differ in import paths, formatting and the license header only.
  `DaveAppFactory`, through which the model deploys the contract, also takes `Create2` from the OpenZeppelin version of this project.
- The factory relies on three behaviors of other contracts in this project, each held by the tests of its owner:
  an application address reserved per caller,
  a validator that only the owner can replace, and only in the deployment block (both in `test/dapp/ApplicationFactory.t.sol`),
  and an `InputBox` that refuses an application address without code (`test/inputs/InputBox.t.sol`).
  The last one is why no input precedes a pair, and why its first epoch is sealed over no inputs.
- No test here runs a validator against these contracts, and none runs a Cartesi Machine.
  A validator node is tested against them in the [sequencer](https://github.com/cartesi/sequencer) repository,
  on the devnet states this project releases.
  So a change to what `DaveConsensus` gives the machine step meets a real machine there, after a release,
  or earlier on a devnet state built from a checkout of this project.

## What is not claimed

- There is no on-chain recovery for a lost or compromised sentry manager key.
  Without the key, rotation stops and settlement continues through the claim staging period.
- The claim staging period is a reaction window, not a fraud proof:
  nothing on the chain tells the guardian that a staged result is wrong.
- The claim staging period is not checked to be long enough for anyone to react.
  It is the choice of whoever creates the pair, and `newDaveApp` accepts zero,
  with which there is no wait and no time for the guardian, with sentries or without.
  The period is among the settings the address of an application binds,
  so it can be read (`getClaimStagingPeriod`) before trusting one.
- Creating a pair is permissionless, and it starts the first epoch's root tournament in the same block.
  If no honest validator joins in time, a lone commitment wins,
  and its outputs Merkle root settles unless the guardian forecloses before acceptance.
  A root tournament that nobody joins finishes without a winner.
- This project does not deploy PRT to a live network.
  The [deployment guide](./deployment.md#the-dave-contracts) says how the two deployments meet.
- The Dave consensus is not deployed to every network this project deploys to.
  It goes where PRT is supported, and PRT says where (PRT's `docs/dispute-game.md`, "Clock model"):
  at the version in use, Ethereum and Sepolia
  (see [Experimental networks](./contracts.md#experimental-networks)).
