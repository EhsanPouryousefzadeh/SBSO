# BBOB-Noisy example and Tier-C study workflow

This directory contains the SBSO implementation of the noisy BBOB example
problems used to exercise continuous stochastic black-box optimisation and the
frozen finite-budget Tier-C study workflow.

The directory contains source code and reproducibility workflows, not the
retained empirical study results. Generated optimisation and validation records,
evidence ledgers, aggregate tables, publication figures, and execution logs are
maintained separately from the public source repository. See the
[repository reproducibility guide](../../docs/REPRODUCIBILITY.md) for evidence
provenance and verification boundaries.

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

The selected functions use Gaussian and uniform observation-noise laws. The
implemented problem family supports additional configurations that are **not**
part of this frozen Tier-C study; the protocol deliberately excludes the
seldom-Cauchy cases.

The protocol does not use cross-solver common random numbers. Equal
macroreplication indices across solvers are identifiers only and are not
paired stochastic observations.

The study reported in the associated article was executed with development
revision `43dc6c3`; this directory is the curated public release of that code,
and its solver settings coincide with those used in the study.

The prospective frozen study definition is implemented in
[`bbobNoisyTierCProtocol.m`](bbobNoisyTierCProtocol.m). Constructing this
protocol performs no optimisation, simulation, validation, persistence, or
file operations. Its prospective execution-status fields describe the frozen
definition; they are **not** a record of completion of the separately retained
empirical study.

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

Four small workflows are provided for integration testing and inspection.
Start MATLAB in the repository root before running:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
addpath(fullfile(pwd, 'examples', 'bbobNoisy'));

rsResult   = run_bbob_noisy_random_search();
absResult  = run_bbob_noisy_archive_band_search();
spsaResult = run_bbob_noisy_spsa();
gpboResult = run_bbob_noisy_gaussian_process_bo();
```

These configurations are intentionally small smoke/integration workflows.
They produce optimisation-time provisional recommendations only and are not
empirical solver-performance comparisons.

`GaussianProcessBO` uses the MathWorks `bayesopt` backend and therefore
requires **Statistics and Machine Learning Toolbox**. The parallel Tier-C
runners require **Parallel Computing Toolbox** (`parpool`, `parfor`); the
serial runners do not require the parallel toolbox.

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
They do not themselves execute optimisation or validation. For an inspection
that does not run experiments, use:

```matlab
protocol = bbobNoisyTierCProtocol();
protocol.Optimisation.OfficialRunCount
protocol.Validation.OfficialRecordCount
```

### Optimisation execution

The finite-budget optimisation workflow is implemented by:

- `run_bbob_noisy_tier_c_optimisation.m`
- `run_bbob_noisy_tier_c_optimisation_run.m`
- `run_bbob_noisy_tier_c_optimisation_parallel.m`

All stochastic evaluations remain mediated through the SBSO evaluation
architecture. The optimisation stage produces provisional recommendations and
optimisation-time evidence only. The full-study execution functions require
an **absolute output directory outside the repository**; they are not
lightweight examples. Tables and figures are derived from retained study
evidence with the read-only reporting utilities below, without running these
functions.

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
endpoint validation result based on 8,192 replications; it does not generate
an additional validation record.

Validation is a separate post-optimisation evidence stage with its own
replication allowance. Validation observations are not fed back into the
completed optimisation search, archive, trace, recommendation, or optimisation
simulation-effort accounting. Separate evaluation stages or recorded seeds
alone do not prove statistical independence.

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

where `FOpt` is the instance-specific reference value and smaller values
indicate smaller validated reference-value gaps for the corresponding problem
instance. Gaps are **not normalised across functions or dimensions**.

For each function–dimension–solver condition, the reporting first summarises
the three stochastic optimisation macroreplications **within each structural
instance**, then averages the five instance-level mean gaps with equal weight.
The instance min–max range is descriptive, not a confidence interval. The
15 observations must not be treated as one homogeneous sample, and equal
macroreplication indices across solvers do not constitute stochastic pairing.

### Frozen study scale

| Evidence stage | Records or runs | Accounted simulation replications |
| --- | ---: | ---: |
| Finite-budget optimisation | 2,880 runs | 1,228,800 |
| Endpoint validation | 2,880 records | 23,592,960 |
| Intermediate checkpoint validation | 1,440 records | 5,898,240 |
| **Total separate validation** | **4,320 records** | **29,491,200** |

These are design and retained-evidence counts, not results of a new execution
when reading this README. The intermediate records cover 25% and 50%
checkpoints only; the endpoint assessment also serves the 100% checkpoint.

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

The retained Tier-C evidence includes optimisation and validation manifests
and auditable optimisation/validation ledgers, including
`D2.14_FINAL_optimisation_evidence_ledger.csv` and
`D2.15_FINAL_validation_evidence_ledger.csv`. Those records and the derived
publication assets are **not** part of this source checkout; external evidence
packages must be checked against their manifests and integrity hashes before
being used for publication reporting. The availability of source workflows is
not, by itself, proof of replaying the frozen study.
