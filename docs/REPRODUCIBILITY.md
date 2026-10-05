# Reproducibility

## Scope

This document describes verification and reproducibility boundaries for the current SBSO public software release. Verification uses the source, examples, and tests in the checked-out repository revision.

## Software setup

Start MATLAB in the repository root and run:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
```

## Current software verification

### Test suite

Run all unit and integration tests from the repository root:

```matlab
addpath(fullfile(pwd, 'scripts'));
results = runAllTests();
```

Test results must be assessed from the returned `matlab.unittest.TestResult` array for the checked-out revision and execution environment.

### RNG seed derivation

`RNGManager` uses `corrected-exact-v2` by default. It applies the documented rolling recurrence with bounded `uint64` arithmetic to the existing MATLAB character-code serialization, so the recurrence is deterministic and does not depend on inexact double-precision multiplication. `legacy-double-v1` preserves the former double-precision calculation only for forensic replay of historical runs; constructing a manager in that mode emits a warning because the historical calculation is affected by systematic seed collisions.

The derivation identity is recorded in replication and evaluation provenance and in archive compatibility metadata. Corrected-mode context batches fail when two contexts derive the same seed. In evaluation seed mode, an `EvaluationOracle` also fails if a later successful evaluation would reuse a seed already used by an earlier successful evaluation handled by that oracle. These safeguards report collisions; they do not alter seeds, identifiers, scenario keys, or protocol metadata. Scenario seed mode retains intentional sharing across evaluations.

The corrected derivation maps context definitions into a 32-bit seed space. A correct deterministic mapping into that finite space cannot guarantee collision freedom for arbitrary inputs or large studies. Studies that predeclare independent contexts should therefore perform and retain an explicit full-study collision preflight before empirical execution; runtime detection remains a safeguard rather than a universal collision-freedom guarantee.

### Finite-study RNG blocks

For studies with a predeclared finite stochastic design, SBSO also provides
explicit finite-study block allocation through `RNGManager` together with
`preflightFiniteStudyRNGBlocks`. The mechanism is intended to make the
declared allocation of finite replication blocks reproducible and
preflight-checkable before empirical execution.

The corresponding runtime and preflight checks are safeguards for the
declared finite study. They do not establish statistical independence merely
from distinct replication identities, and they do not convert a finite seed
space into a universal collision-free construction for arbitrary studies.
The study-specific protocol, allocation bounds, RNG provenance, and
preflight outcome remain part of the reproducibility record.

### RNG archive compatibility

Archive compatibility treats `RNGProtocolId`, `SeedMode`, `SeedDerivationId`, `StreamType`, and `UseStreams` as distinct parts of the declared random-number execution regime. Batches that differ in any of these fields are not pooled. Historical values are recovered only from recorded provenance; missing values remain unspecified and are not inferred from current defaults.

`GlobalSeed` is recorded provenance and an input to the seed schedule, but it is not by itself an archive incompatibility. Distinct global seeds may supply additional disjoint Monte Carlo evidence under an otherwise identical declared regime. Existing recorded-context overlap checks still apply.

Archive compatibility permits pooling under the declared software and provenance contracts. It does not prove independence, identical distribution, or collision freedom of the pooled observations.

### Common workflow verification

The noisy-quadratic conformance runner executes the common optimisation and separate-validation workflow for all four solvers:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
addpath(fullfile(pwd, 'examples', 'noisyQuadratic'));
conformance = run_noisy_quadratic_common_workflow_conformance();
```

This is software-conformance evidence for evaluation mediation, budget and archive accounting, validation separation, and normalised in-memory records. The associated [conformance](../tests/integration/testNoisyQuadraticCommonWorkflowConformance.m) and [export reconstruction](../tests/integration/testNoisyQuadraticCommonWorkflowConformanceExport.m) integration tests exercise those contracts. The executions are not empirical macro-replications and do not rank solver performance.

### BBOB-Noisy Tier-C workflow

The public
[`examples/bbobNoisy`](../examples/bbobNoisy/README.md) directory contains
the source implementation and retained tests for the frozen finite-budget
Tier-C workflow. The workflow separates optimisation, recommendation
extraction, post-optimisation validation, and read-only reporting.

Generated optimisation and validation evidence is intentionally not stored in
the public source repository. Reproducing an empirical study therefore
requires the corresponding study evidence/configuration in addition to the
checked-out source revision and MATLAB environment.

## Reproducibility boundaries

Verification of the current software release uses the checked-out source tree and its retained test suite. Reproducible execution depends on recording the source revision, MATLAB and toolbox environment, problem and solver configuration, and RNG provenance needed by the workflow. The common-workflow executions are software-conformance checks, not empirical solver comparisons. They do not establish global optimality, exact convergence, statistical superiority, or general solver superiority.
