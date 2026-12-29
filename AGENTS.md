This is a Blood package (`package.blood` + `.blood` files).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and
`blood guide list` for all topics. Run `blood check` and `blood test` after edits.

Build the CLI with `blood build -o breaker`.

# Using BloodBreaker as an agent

The point of this tool is that it separates *a model thinks there is a bug* from *the bug
reproduces on the real contract*. Only report the second kind to a human.

## The loop

```sh
breaker scan <path> --json                      # 1. cheap, no spec needed
breaker scaffold vault <path> --contract X      # 2. skeleton with every action listed
#    fill in `bindings` from the ABI
breaker verify spec.json --json                 # 3. forge decides
```

Read the exit code before parsing: `0` nothing at or above `--fail-on`, `1` findings, `2` usage
or tool error.

On `BOUND HIT`, widen the box rather than reading it as clean: `--max-depth <n>` and
`--max-states <n>` work on every command that takes a spec and override the spec's own `params`.
A bound of `0` or a non-number exits `2` instead of falling back, because a zero-depth search
reports `PROVED` from an empty state space.

## Reading a finding

- `confidence: "confirmed"` — `forge` replayed the sequence against the real contract and the
  loss reproduced. This is a fact. Report it, and attach `attack`.
- `confidence: "refuted"` — the model found a sequence; the real contract did not fall for it.
  This is a modelling artefact. **Do not report it as a bug.**
- `confidence: "inconclusive"` — the PoC compiled but reverted before its assertion, so the attack
  was never actually tried. **This is not a negative result.** Finish the harness `setUp` (the
  spec's `imports` / `setup_extra` / `deploy` fields) and run it again.
- `confidence: "unverified"` — a model found a sequence against the *archetype*, and nothing has
  checked it against your contract. `breaker check` can only ever produce this, and so does
  `verify`/`audit` when `forge` is missing — check `tools_missing`. Never report it as a bug; run
  `breaker verify` to adjudicate, or chase it by hand.
- `confidence: "high" | "medium" | "low"` — a detector's opinion, unverified. Triage it.
- `tools_missing` non-empty — something did not run. A short `findings` list does not mean clean.
- `bound` — present on every model verdict. "No counterexample" is always relative to it.

## Writing a spec

`bindings` maps an archetype action to the real function signature. Full signatures, because they
disambiguate overloads; the PoC generator takes the name from them.

```json
{
  "archetype": "vault",
  "root": "path/to/foundry/project",
  "path": "src/Vault.sol",
  "contract": "Vault",
  "bug_1": true, "bug_2": true,
  "check_1": true, "check_2": true,
  "params": { "attacker_funds": 4, "victim_funds": 3, "trade_cap": 3, "max_depth": 18 },
  "bindings": [
    { "action": "deposit", "call": "deposit(uint256)" },
    { "action": "redeem",  "call": "redeem(uint256)" },
    { "action": "shares",  "call": "shares(address)" },
    { "action": "total_assets", "call": "totalAssets()" }
  ]
}
```

`bug_1` / `bug_2` are the modelled weaknesses, `check_1` / `check_2` the invariants.
`breaker archetypes` prints what each one means for the archetype you picked. Switching a bug off
asks whether a mitigation actually closes the hole; switching an invariant off asks which
property breaks first.

Keep `params` small. The state space is exhaustive, so `trade_cap` and `max_depth` cost more than
they look like they do. The defaults close all three archetypes in well under a second.

## Adding an archetype

A model is a `verify.Model<State, Act>` impl: `init`, `actions`, `step`, `check`. See
`vault.blood` — it is the shortest. Then:

1. Add a `run_*` in `engine.blood` following the existing shape.
2. Add the name to `Spec.solve`, `scaffold` and `archetype_help` in `spec.blood`.
3. Add a `*_tests.blood` asserting the bug toggle flips `PROVED` to `VIOLATED`. That test is the
   point: an archetype whose patched form does not prove is not finished.
4. Teach `poc.blood` to emit calls for its actions, or let it fall through to the sequence-only
   output. Do not emit a test that stands up its own mock venue and then asserts against it.

## Things that are easy to get wrong here

- `--match-contract` in `forge` is a regex. PoC suites are named `Breaker_<Contract>` and the
  runner anchors the pattern, because `Breaker_Vault` otherwise matches `Breaker_VaultFixed` and
  a sibling's failure silently refutes a real finding.
- A PoC that reverts in `setUp` or mid-sequence is `inconclusive`, never `refuted`. Only a failed
  assertion refutes. Collapsing the two turns a harness bug into a clean bill of health.
- PoC amounts are raw token units, never scaled by decimals. The rounding attacks live in the
  last integer unit; scaling by `1e18` steps over the bug.
- Invariants must tolerate exactly one rounding quantum and no more. Rounding down always costs
  the honest party something; what separates dust from theft is where the unit went.
