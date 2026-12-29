# BloodBreaker

**Finds the attack, then proves it on your contract.**

A smart-contract vulnerability CLI, written in [Blood](https://blood-lang.org). It runs the
detectors you already have, and then does the thing they do not: lifts a protocol into a bounded
state machine, searches it for a **multi-transaction attack sequence**, compiles that sequence
into a Foundry test, and runs it against the real contract so `forge` — not the model — decides
whether the finding is real.

> Pre-alpha, on a pre-1.0 toolchain. It finds real bugs and refutes its own false ones, but it is
> not a replacement for an audit.

## Why this exists

Slither finds patterns in one function. Halmos proves assertions about one call. Neither answers
*"is there a sequence of transactions that takes money out of here"* — and that is where protocol
bugs live.

Here is the project's own fixture, a vault with a planted share-inflation bug. Slither finds
seven issues on it. **None of them is the bug:**

```
$ breaker scan fixtures/evm
  7 findings — 0 critical, 2 high, 3 medium, 1 low, 1 info
  high     ... ignores return value by asset.transfer(...)     slither/unchecked-transfer
  high     ... ignores return value by asset.transferFrom(...) slither/unchecked-transfer
  medium   ... uses a dangerous strict equality                slither/incorrect-equality
  medium   Reentrancy in Vault.deposit(uint256)                slither/reentrancy-no-eth
  ...
```

All true, all beside the point. Now the model layer:

```
$ breaker verify fixtures/evm/vault.model.json
  critical CONFIRMED on-chain: no_honest_loss broken in 3 actions
           breaker/vault.no_honest_loss  src/Vault.sol  Vault
           Shortest counterexample: 3 actions, found after 101 states.

           attack sequence:
             1. attacker deposits 1
                  vault assets 1   shares out 1   depositor redeemable 3
             2. attacker donates 2 straight to the vault
                  vault assets 3   shares out 1   depositor redeemable 3
             3. depositor deposits 2   <- breaks no_honest_loss
                  vault assets 5   shares out 1   depositor redeemable 1
                  depositor loss 2   stranded as dust 0
```

`CONFIRMED on-chain` is not the model's opinion. BloodBreaker wrote
`fixtures/evm/test/Breaker_Vault.t.sol`, ran `forge test`, and the attack reproduced.

**And it refutes itself.** The same command against the patched contract, which adds a virtual
share offset and reverts on a zero-share mint:

```
$ breaker verify fixtures/evm/vaultfixed.model.json
  info     refuted on the real contract: no_honest_loss broken in 3 actions
           The model found this sequence, but replaying it against the real contract did not
           reproduce the loss, so it is a modelling artefact rather than a bug.
```

A tool that only ever agrees with its own model launders a guess into a finding. This one does
not, and the test suite enforces that.

## Install

Needs the [Blood toolchain](https://blood-lang.org) to build. Nothing else is required at build
time; the analysers below are looked up on `PATH` when you run it.

```sh
export PATH="$HOME/.blood/bin:$PATH"
./tools/install.sh          # builds, then installs to ~/.local/bin/breaker
breaker doctor
```

`PREFIX=/opt/homebrew ./tools/install.sh` installs system-wide instead. The script warns if the
target directory is not on your `PATH`.

The binary is self-contained — it links only `libSystem`, takes every path as an argument, and
needs neither the Blood toolchain nor this repository at run time, so it works from any
directory once installed.

To build without installing: `blood build -o breaker`.

| Tool | Used for | Without it |
| --- | --- | --- |
| `slither` | EVM static detectors | `scan` reports it missing and finds nothing on EVM |
| `forge` | running the generated PoC | `verify`/`audit` write the PoC but cannot decide |
| — | model checking, attack synthesis, Solana scanning | built in, always available |

Halmos is **not** wired in. It is a good fit for the per-function half of this problem and an
adapter would slot beside `slither.blood`, but none exists yet and `doctor` does not pretend
otherwise.

## Commands

```
breaker doctor                        which external analysers are available
breaker scan <path>                   every applicable detector over a project
breaker archetypes                    the built-in protocol models
breaker scaffold <archetype> <path>   a model spec skeleton to fill in
breaker check <spec.json>             model-check and synthesise the attack
breaker poc <spec.json>               compile that attack into a Foundry test
breaker verify <spec.json>            write the test, run forge, report the verdict
breaker audit <path> [spec.json]      scan, then check and verify together
```

Flags: `--json`, `--quiet`, `--fail-on <severity>` (default `medium`), `-o <file>`,
`--root`, `--contract`, `--no-slither`, `--max-depth <n>`, `--max-states <n>`.

Exit codes: **0** nothing at or above `--fail-on`, **1** something found, **2** usage or tool error.

## The archetypes

A spec binds one built-in protocol model to one real contract. The archetype carries the
semantics and the invariants; you say which real function plays each role.

| Archetype | Models | Invariants |
| --- | --- | --- |
| `vault` | ERC-4626 share ledger — deposit, redeem, donate | `no_honest_loss`, `no_attacker_profit` |
| `amm` | constant-product pool — swap, honest trader | `k_monotonic`, `reserves_nonzero`, `order_advantage`, `flash_profit` |
| `margin` | order book with a lagging mark — open, fill, mark, liquidate | `no_bad_debt`, `no_unbacked_position`, `order_decides_the_loss` |
| `lending` | money market — post, borrow, repay, accrue, drop, tick, liquidate | `no_stuck_liquidation`, `debt_conservation`, `liquidation_pays_its_cost` |
| `bonding` | launchpad curve — buy, sell, graduate | `collateral_covers_redeemable`, `graduate_once` |
| `staking` | liquid staking token — stake, request, claim, report | `rate_only_moves_on_report`, `queue_fully_backed` |
| `bridge` | vote-then-execute bridge — lock, forge, approve, execute | `backing_holds`, `one_payout_per_request`, `float_goes_to_whoever_is_first` |
| `oracle` | a price feed and the contract that trusts it — drift, publish, trade | `no_stale_settlement`, `bounded_deviation`, `order_against_the_update` |

Each carries switchable weaknesses. Leave them on to ask *is this reachable at all*; switch one
off to ask *does my mitigation actually close it*. `breaker archetypes` prints the full list.

## Solana

Anchor projects are detected from `Anchor.toml` and scanned for the account-validation mistakes
behind most Solana losses: missing `Signer`, an authority never tied by `has_one`, raw
`AccountInfo` with no `/// CHECK:` justification, PDA seeds without a `bump`, unconstrained
`close =`, and CPI without verifying the callee.

```
$ breaker scan fixtures/solana
  high     `Withdraw` authorises nothing: no account in it is a Signer    solana/missing-signer
  high     `Withdraw` names an authority but never ties it to the account solana/missing-has-one
  medium   `Withdraw` derives a PDA from seeds with no `bump`             solana/pda-without-bump
  medium   `Withdraw` holds a raw account with no `/// CHECK:`            solana/unchecked-account
```

**This half is lexical, and says so.** There is no Rust parser available, so the scanner reads
`#[derive(Accounts)]` blocks as text. It cannot tell a missing check from one performed three
functions away, which is why nothing here is reported above medium confidence. It does not flag
the two correctly-written contexts in the fixture, and a test holds it to that.

## For agents

Everything is JSON-first and the exit code is meaningful before anything is parsed.

```sh
breaker audit ./ model.json --json --fail-on high
```

```jsonc
{
  "target": "...", "chain": "evm",
  "tools_run": ["slither", "breaker"],     // what actually ran …
  "tools_missing": [],                     // … so "clean" is never confused with "never looked"
  "counts":   { "critical": 1, "high": 2, ... },
  "findings": [{
    "id": "breaker/vault.no_honest_loss",  // stable: group and suppress without parsing prose
    "tool": "breaker",
    "severity": "critical",
    "confidence": "confirmed",             // confirmed | refuted | inconclusive | unverified | high | medium | low
    "attack": [ { "n": 1, "action": "attacker deposits 1", "state": [...] } ],
    "bound": "Shortest counterexample: 3 actions, found after 101 states."
  }]
}
```

The loop an agent should run:

1. `breaker scan <path> --json` — cheap, no spec needed.
2. `breaker scaffold vault <path> --contract X` — a skeleton with every action listed.
3. Fill in `bindings` from the ABI. Nothing else has to be written by hand.
4. `breaker verify spec.json --json` — `confidence: "confirmed"` means `forge` reproduced it on
   the real contract. Only those are worth reporting to a human.

A model finding is only ever one of three things, and the tool never blurs them:

| | meaning |
| --- | --- |
| `medium` / `unverified` | the archetype breaks, but nothing read your contract. A hypothesis. |
| `critical` / `confirmed` | `forge` replayed the sequence on your contract and it reproduced. |
| `info` / `refuted` | the sequence ran in full and its assertion failed. Not a bug here. |
| `medium` / `inconclusive` | the PoC compiled but reverted before its assertion. Nothing was learned — usually the target needs setup the harness does not do. |
| `medium` / `low` | the PoC did not compile. Nothing was learned. |

Only `confirmed` is a fact. The last three are all *"ask again properly"*, and the tool keeps them
distinct because collapsing them into "refuted" is the easiest way for a scanner to lie. Non-confirmed
PoCs are deleted rather than left failing in your test suite.

`breaker check` can only ever produce the first. `breaker verify` and `breaker audit` adjudicate:
both write the PoC and let `forge` decide.

See `AGENTS.md` for the full protocol.

## Game theory: who is paid to keep this working

Every invariant above asks whether the protocol *can* be broken. That is only half of a protocol
review, and the cheaper half. The other half asks whether anyone is paid to keep it working — and
a protocol can fail that while every line of its code is correct.

`lending` carries the first of these as `check_3`:

```
$ breaker check market.json          # bug_3 on: seizure pays no bonus
  medium   unverified: the lending model breaks liquidation_pays_its_cost in 8 actions

    8. collateral loses a tick of value   <- breaks liquidation_pays_its_cost
         collateral worth      21
         debt                  22
         seizure opens above   18
         liquidator takes home 0
         underwater            1
         liquidation allowed   1
```

Read the last three lines together. The position is underwater, **liquidation is permitted**, and
the liquidator takes home nothing — and did at every state on the way down. There is no bug here
for a detector to find: `liquidate()` is correct, callable, and permissioned exactly as intended.
It simply will not be called. Slither cannot see this, and neither can a per-function prover,
because nothing in any single function is wrong.

Note what the invariant is *not*. "Every liquidatable position is profitable to liquidate" is too
strong — it is false at the boundary of every real market. The property is a path property: **no
position reaches insolvency without having passed through a state where clearing it paid**. The
model carries the witness (`had_window`) in its state, so the search answers it directly: not "a
liquidator declined" but "a liquidator was never offered the job".

### Order advantage: what being first is worth

The second game is sequencing. For every reachable state, `check_3` on `amm` and `margin` takes
each pair of pending transactions belonging to **different parties**, runs both orderings to
settlement, and measures what the first mover gained:

```
$ breaker check pool.json            # bug_1 OFF: a pool that quotes perfectly
  medium   unverified: being sequenced first is worth 1 here

    0. both pending: attacker swaps 3 X -> Y, and an honest trader swaps 2 X -> Y
    1. if attacker is sequenced first, once settled    attacker Y 2   trader got Y 1
    2. if trader goes first instead, once settled      attacker Y 1   trader got Y 1
```

Note the bug is switched **off**. A constant-product pool with a flawless quote still pays for
priority, because the price depends on who lands first — which is why "fix the rounding" does not
fix MEV, and why a safety invariant can never find this: both orderings are perfectly legal.

On `margin` the same scan measures the protocol's own loss rather than a trader's gain:

```
  medium   unverified: being sequenced first is worth 2 here   breaker/margin.order_decides_the_loss

    1. if oracle is sequenced first, once settled     bad debt 0
    2. if market goes first instead, once settled     bad debt 2
```

Whoever orders the block chooses whether this position costs the protocol nothing or two. Parties
acting for the protocol — a keeper, an oracle — are "paid" in losses avoided, which is what makes
*better off going first* meaningful for a party that collects nothing.

Two details the scan gets right and a naive version would not. **Pre-emption counts**: if going
second means the other party's transaction removed your option entirely, that is the sharpest
ordering advantage there is, not a pair to skip — and it cuts both ways. And **payoffs are
measured after settlement**: a margin book's game needs three steps (a fill moves the book, the
mark catches up, the loss becomes real on liquidation), so measured immediately both orderings
look identical and the game vanishes.

### Proving a game

A game-theoretic finding is a hypothesis like any other, and the same rule applies: only `forge`
can turn it into a fact. `breaker verify` adjudicates `amm` ordering findings by running **both
orderings from one state** in a single test, using `vm.snapshotState` to rewind between them:

```solidity
uint256 snap = vm.snapshotState();

vm.prank(attacker); target.swapXY(3);     // ordering one
vm.prank(trader);   target.swapXY(2);
uint256 goingFirst = held();

vm.revertToState(snap);

vm.prank(trader);   target.swapXY(2);     // the same two, the other way round
vm.prank(attacker); target.swapXY(3);
uint256 goingSecond = held();

assertGt(goingFirst, goingSecond, "sequencing is worth nothing here");
```

Nothing there asserts a bug. It measures what priority is worth on the deployed curve, and the
two fixtures settle it both ways:

```
$ breaker verify pool.model.json         # a correctly written constant-product pool
  high     CONFIRMED on-chain: being sequenced first is worth 1 here

$ breaker verify poolfixed.model.json    # the same two tokens at a fixed 1:1 rate
  info     refuted on the real contract: sequencing buys nothing here
```

`Pool.sol` has **no planted bug** — unlike every other fixture here, there is nothing in it to
patch. That is the finding: a price that depends on who trades first costs the people trading,
and the cost is measurable. `PoolFixed.sol` exists to keep the scan honest, because one that
reports an ordering advantage against every contract is reporting its own archetype rather than
anybody's code. A test holds both directions.

Confirmed ordering findings are filed **high**, not critical: both orderings are legal and
nothing was stolen, so filing them level with a drained vault would be dishonest.

### The flash-loan game

The third game is not about a protocol type at all, which is the point: a flash loan removes the
two things that normally keep an attacker honest. They need no capital, and nobody else gets a
transaction in edgewise. So `check_4` searches **only the attacker's own calls** for a
self-contained sequence that ends ahead:

```
$ breaker verify poolrounding.model.json    # the same pool, quote rounding up instead of down
  critical CONFIRMED on-chain: one transaction with borrowed capital ends ahead

    1. attacker swaps 2 X -> Y   ...   6. attacker swaps 3 Y -> X   <- breaks flash_profit
         attacker X 13   attacker Y 5        (borrowed 10)

$ breaker verify poolflash.model.json       # the correctly rounded pool
  info     no self-contained sequence with borrowed capital ends ahead
```

Filed `critical` where the ordering game is filed `high`, and the difference is the whole point:
this one needs no counterparty, no capital and no waiting. Anybody can run it today for the price
of the gas. The PoC mints the borrowed amount in `setUp` and asserts the attacker ends holding
strictly more — which is the loan repaid plus the remainder.

Note that the same pool is clean under the ordering game's sibling test and dirty here, and the
correctly-rounded pool is the reverse: sequencing pays on it, arithmetic does not. **Three games,
three different answers about the same contract**, which is why they are three checks.

### The same scan, on a bridge and an oracle

Both of these answer the ordering question with no bug switched on at all.

A bridge keeps a float on the destination chain. When it cannot cover every valid claim, the
ordering **is** the outcome — a bank run in miniature:

```
$ breaker check bridge.json      # bug_1 and bug_2 both OFF
  medium   unverified: being sequenced first is worth 3 here

    if bob is sequenced first:     float 0   alice received 0   bob received 3
    if alice goes first instead:   float 0   alice received 3   bob received 0
```

Two valid messages, one float, and whoever executes first is made whole. A test holds the other
direction too: give the bridge a float that covers everybody and the scan must come back empty.

An oracle's is the classic latency arbitrage, and the pair is the publish against the trade:

```
  medium   unverified: being sequenced first is worth 1 here

    if oracle is sequenced first:    feed 11   worth 11   stale when it traded 0   taken 0
    if attacker goes first instead:  feed 11   worth 11   stale when it traded 1   taken 1
```

One detail that took a correction. The asset's price moving is **not** a transaction: nobody
submits it and no sequencer can place it, so pairing it against a trade reports a race nobody can
actually sell. Those state changes now carry the reserved actor name `world` and the scan skips
them — which is what turns the oracle's finding from "the market moved first" into the publish
against the trade, the one somebody really bids for.

### Adding a game to a protocol this does not model yet

A bridge, an oracle, a CDP — the extension point is one trait. `Game` asks four things: who an
action belongs to, what that party is maximising, what the protocol itself does next, and how to
tabulate a state. Implement it for an archetype and all three scans work on it, because the
scanners are generic over `verify.Model` and know nothing about any particular protocol.

The incentive questions each archetype poses are listed by `breaker archetypes` as `check_3` and
`check_4`. Where an archetype has neither, the game has not been modelled yet — not that there
isn't one.

## The bound, stated honestly

Model checking a bounded state space proves something about a box. BloodBreaker always prints
the size of that box next to the verdict, and uses three words rather than two:

- `VIOLATED` — a counterexample exists, with the shortest one attached.
- `PROVED` — no counterexample within *N* actions over *M* reachable states. Outside that bound
  it proves nothing.
- `BOUND HIT` — the search stopped before closing the space. Neither proved nor broken, and it is
  reported as its own verdict rather than quietly rounded down to "clean".

`--max-depth <n>` and `--max-states <n>` resize that box from the command line, on every command
that takes a spec — widening it is how you ask for a longer attack sequence than the spec's own
18 actions:

```sh
breaker verify spec.json --max-depth 24 --max-states 200000
breaker check  spec.json --max-depth 2     # too shallow for the fixture's 3-action attack
  info     search hit its bound before closing the state space
```

A bound of `0`, or one that is not a number, is refused with exit 2 rather than defaulted. A
zero-depth search explores nothing, so every invariant holds vacuously and the run would report
`PROVED` — a clean bill of health handed out for free, which is the one failure mode this tool
must not have.

The models are quantised on purpose: two or three actors, capped balances, small discrete
amounts. That is what makes exhaustive search finish in milliseconds, and it is also why a clean
result is evidence rather than a guarantee.

## What it does not do

- **No automatic lifting.** A contract is bound to one of the hand-written archetypes by a spec
  you (or an agent) fill in. Deriving a sound state machine from arbitrary Solidity is a research
  problem, not a flag.
- **The generated harness only deploys.** It does not register, prime, or configure the target.
  Anything needing more than a constructor reaches `inconclusive`, and you finish the `setUp`
  yourself via `imports`, `setup_extra` and `deploy` in the spec, or with `breaker poc -o`.
- **No Halmos or Anchor integration**, despite both being useful here.
- **No PoC for `margin`, `lending`, `staking`, `bridge` or `oracle`.** Reproducing them needs a
  venue the generator cannot stand up — a live order book and a mark oracle for `margin`, a movable
  price oracle and an advanceable interest clock for `lending`, a drivable validator report for
  `staking`, a signing validator set and a second chain for `bridge`, a feed that can be moved and
  stalled independently of its reader for `oracle`. A generated harness standing those up would be asserting against
  its own mock, so each emits the sequence as a checklist naming what it would need. In practice a
  finding from either can never get past `unverified`: treat it as a lead to chase by hand, never
  as a result. `vault` and `bonding` have PoC generators for their safety findings, and `amm` has
  one for its ordering finding, so those are the three that reach `confirmed`.
- **The Solana half is lexical**, not dataflow. See above.
- **Nothing reads deployed bytecode.** Source and build artefacts only.

## Layout

```
cli.blood        subcommands, flags, exit codes
scan.blood       chain detection and detector dispatch
slither.blood    Slither's JSON, normalised
solana.blood     Anchor IDL and Rust source detectors
spec.blood       the model spec: archetype bound to a real contract
engine.blood     bounded exploration and deterministic replay
amm/vault/clob   the protocol archetypes and their invariants
game.blood       the ordering and flash scans: what position in the block is worth
bridge.blood     vote-then-execute bridge: lock, quorum, pay from a float
oracle.blood     a price feed and the contract that trusts it
lending.blood    money market: accrual clock, solvency check, liquidation gate
bonding.blood    launchpad curve: mint up it, burn down it, graduate once
staking.blood    liquid staking: pooled assets, issued shares, a withdrawal queue
poc.blood        attack -> Foundry test, and the forge verdict
finding.blood    the one schema every adapter lands in
report.blood     text and JSON rendering
attic/           the interactive pkg/ui front end, parked (see attic/README.md)
```

## Tests

```sh
blood test
```

71 tests. The model checker is tested against its own archetypes (bug on → `VIOLATED`, patched →
`PROVED`, bound narrowed → `BOUND HIT`), the adapters against the real fixtures, and the whole
pipeline end to end: `forge` must confirm the attack on the vulnerable vault **and refute it on
the patched one**.

### Proving a PoC

`harness_tests.blood` is the harness for that last part. One fixture contract per verdict, and
one line per case:

```blood
expect_poc(vault_fixture("Vault"),           "confirmed",    Severity.Critical.label())
expect_poc(vault_fixture("VaultFixed"),      "refuted",      Severity.Info.label())
expect_poc(vault_fixture("VaultNeedsSetup"), "inconclusive", Severity.Medium.label())
expect_poc(curve_fixture("Curve"),           "confirmed",    Severity.Critical.label())
expect_poc(curve_fixture("CurveFixed"),      "refuted",      Severity.Info.label())
```

`expect_poc` solves the spec, writes the PoC, runs `forge`, and asserts three things: the
confidence `forge` arrived at, the severity travelling with it (that is what `--fail-on`
brackets, so a mismatch is invisible to an agent reading the exit code), and that a PoC file
survives **only** when confirmed. To cover a new target, add a contract to `fixtures/evm/src` and
a line here — `vault_fixture` names it and nothing else has to be written.

The fourth verdict, `low` (the PoC did not compile), is not driven by the suite: asserting it
means leaving Solidity that `solc` rejects in the shared fixture project, and `blood test` runs in
parallel, so every other test compiling that project at the same moment fails too. It needs a
project of its own; until then it is a manual check, and `harness_tests.blood` says so.
