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

### Protocol and manifests

The frozen Tier-C study definition and prospective record manifests are
implemented in:

- `bbobNoisyTierCProtocol.m`
- `bbobNoisyTierCOptimisationManifest.m`
- `bbobNoisyTierCValidationManifest.m`

These files define the study configuration and expected record structure.
They do not themselves execute optimisation or validation.

### Optimisation execution

The finite-budget optimisation workflow is implemented by:

- `run_bbob_noisy_tier_c_optimisation.m`
- `run_bbob_noisy_tier_c_optimisation_run.m`
- `run_bbob_noisy_tier_c_optimisation_parallel.m`

All stochastic evaluations remain mediated through the SBSO evaluation
architecture. The optimisation stage produces provisional recommendations and
optimisation-time evidence only.

### Recommendation extraction

Completed optimisation evidence is processed by:

- `extract_bbob_noisy_tier_c_recommendations.m`

Recommendation extraction operates on completed optimisation records. It does
not introduce an additional optimisation stage and does not use validation
evidence to revise the completed search.

### Separate validation

The post-optimisation validation workflow is implemented by:

- `run_bbob_noisy_tier_c_validation.m`
- `run_bbob_noisy_tier_c_validation_record.m`
- `run_bbob_noisy_tier_c_validation_parallel.m`

Endpoint recommendations are assessed using 8,192 separate validation
replications.

The predefined longitudinal subset contains functions `101`, `105`, `113`,
and `129` at dimensions `2`, `10`, and `40`. Recommendations recorded at the
25% and 50% optimisation-budget checkpoints are assessed using 4,096
validation replications. The 100% checkpoint reuses the corresponding
endpoint validation result based on 8,192 replications.

Validation is a separate post-optimisation evidence stage. Validation
observations are not fed back into the completed optimisation search,
archive, trace, recommendation, or simulation-effort accounting.

### Record checking and audits

Persisted optimisation and validation records can be checked using:

- `validate_bbob_noisy_tier_c_run_record.m`
- `validate_bbob_noisy_tier_c_validation_record.m`
- `audit_bbob_noisy_tier_c_optimisation.m`
- `audit_bbob_noisy_tier_c_validation.m`

These utilities check the corresponding study records and evidence structure.
They do not replace the optimisation or validation stages.

### Read-only reporting derivation

Validation-time reporting quantities are derived using:

- `build_bbob_noisy_tier_c_reporting.m`
- `summarize_bbob_noisy_tier_c_endpoints.m`
- `summarize_bbob_noisy_tier_c_progress.m`

These utilities operate on completed evidence and do not rerun optimisation or
validation.

The principal reported metric is the validated reference-value gap

```text
Delta_val = ValidatedMean - FOpt
```

where smaller values indicate smaller validated reference-value gaps for the
corresponding BBOB problem instance.

Reporting retains the structural instance as an explicit aggregation level.
The five structural instances are not replaced by a homogeneous pool of the
three stochastic optimisation macroreplications associated with each
instance.

## Interpretation boundary

The BBOB workflows are finite-budget stochastic experiments.
Optimisation-time estimates are search information rather than final
performance measurements.

The public implementation and retained tests do not establish deterministic
global optimality, exact convergence, universal solver superiority, or a
global ranking of the four solvers.

Archive-based Lipschitz quantities and band scores are heuristic acquisition
quantities under Monte Carlo noise rather than certified deterministic bounds
or confidence statements.

Generated Tier-C optimisation records, validation records, aggregate result
tables, publication figures, logs, evidence ledgers, and other empirical
study outputs are maintained separately from the public software source tree.
