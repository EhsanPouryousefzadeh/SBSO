# BBOB-Noisy example and Tier-C study workflow

This directory contains the SBSO implementation of the noisy BBOB example
problems used to exercise continuous stochastic black-box optimisation and the
frozen finite-budget Tier-C study workflow.

The directory contains source and reproducibility code only. Generated
optimisation records, validation records, aggregate result tables, publication
figures, logs, evidence ledgers, and other empirical study outputs are not
stored in the public source repository.

## Scope

The implemented frozen Tier-C protocol uses:

- functions `101`, `105`, `113`, `117`, `119`, `123`, `125`, and `129`;
- dimensions `2`, `3`, `5`, `10`, `20`, and `40`;
- structural instances `1:5`;
- three stochastic optimisation macroreplications per structural instance;
- `RandomSearch`, `ArchiveBandSearch`, `SPSA`, and `GaussianProcessBO`;
- an optimisation batch size of eight simulation replications;
- finite optimisation budgets defined by `B(D) = 64*min(D,10)`;
- checkpoints at 25%, 50%, and 100% of the optimisation budget.

The protocol does not use cross-solver common random numbers. Equal
macroreplication indices across solvers are identifiers only and are not
paired stochastic observations.

The prospective frozen study definition is implemented in
`bbobNoisyTierCProtocol.m`.

Constructing the protocol performs no optimisation, simulation, validation,
persistence, or file operations.

## Problem implementation

The principal problem-definition and simulation files are:

- `bbobNoisySpecification.m`
- `buildBBOBNoisyStructure.m`
- `evaluateBBOBNoisyDeterministic.m`
- `applyBBOBNoisyLaw.m`
- `bbobNoisySimulator.m`
- `makeBBOBNoisyInstance.m`
- `makeBBOBNoisyProblem.m`

Additional helpers implement the monotone transformation and analytical
observation-moment calculations used by the example and its tests.

All stochastic simulation evaluations used by SBSO solvers remain mediated
through `sbso.core.EvaluationOracle`.

## Lightweight solver workflows

Four small workflows are provided for integration testing and inspection:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
addpath(fullfile(pwd, 'examples', 'bbobNoisy'));

rs   = run_bbob_noisy_random_search();
abs  = run_bbob_noisy_archive_band_search();
spsa = run_bbob_noisy_spsa();
gpbo = run_bbob_noisy_gaussian_process_bo();
```

These configurations are intentionally small smoke/integration workflows.
They produce optimisation-time provisional recommendations only and are not
empirical solver-performance comparisons.

`GaussianProcessBO` uses the MathWorks `bayesopt` backend and therefore
requires Statistics and Machine Learning Toolbox.

The solver recommendation semantics are not artificially made identical.
In the frozen Tier-C protocol:

- `RandomSearch` uses an evaluated recommendation with archive evidence;
- `ArchiveBandSearch` uses an evaluated recommendation with archive evidence;
- `SPSA` may return a final iterate that was not itself evaluated during search;
- `GaussianProcessBO` uses a visited recommendation with archive evidence.

## Frozen Tier-C workflow

The Tier-C source implements the following evidence lifecycle:

```text
frozen protocol
  -> optimisation manifest
  -> finite-budget optimisation
  -> fixed recommendation extraction
  -> validation manifest
  -> separate post-optimisation validation
  -> record validation and audit
  -> read-only reporting derivation
```
