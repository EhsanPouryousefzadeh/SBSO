# Reproducibility

## Scope

This document distinguishes **software verification**, **workflow conformance**, **stochastic-run replay**, **frozen empirical evidence checking**, and **publication reporting**. It applies to the source and tests in the checked-out revision; scientific claims and figures must be assessed against the separately retained evidence, not inferred from passing software tests alone.

SBSO implements an explicit stochastic-evidence lifecycle: oracle evaluation, Monte Carlo estimation, admission-controlled pooling, solver-specific optimisation, recommendation, separate post-optimisation validation, and reporting. The implementation is authoritative for the software capabilities described below.

## Software setup

Start MATLAB in the repository root and run:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
```

### Recorded verification

The recorded test evidence has three parts:

| Revision | Evidence |
| --- | --- |
| `457b1d2423cddff1132965cf9ed00945c37fbc76` (public) | Full suite under MATLAB R2026a Update 4 (`26.1.0.3312084`): 740 passed, 0 failed, 0 incomplete. Retained as the audit bundle `SBSO-public-release-verification-457b1d2423cd` (per-test results, summary, execution log and checksums). |
| Development tree containing the corrections later released in `5f920e5` | Same MATLAB release: unit collection 541/541 passed, including the 28 focused archive-compatibility tests; applicable integration subset 248/248 passed. The 193 tests that execute full optimisation, benchmark or publication workflows were excluded from this run by design. |
| `5f920e5` (public) | The verified corrections were transferred file by file as reviewed changes. No separate full-suite run of this revision is recorded. |

The corrections strengthened archive admission (exact decision identity and structured mandatory compatibility fields), the handling of single-row observations, Student-t half-widths, per-decision replication accounting, validation candidate checks, and file-integrity and source-revision checks for official study runs (see [CHANGELOG](../CHANGELOG.md)). R2026a Update 4 is the tested release, not a declared minimum. Check the revision you are using with `git rev-parse HEAD`; a different revision or environment needs its own test run.

`GaussianProcessBO` requires the MathWorks Statistics and Machine Learning Toolbox (`bayesopt`, `optimizableVariable`, and `bestPoint`). The BBOB `*_parallel.m` runners additionally require **Parallel Computing Toolbox** for `parpool` and `parfor` execution. These dependencies are workflow-specific rather than guarantees of identical execution across environments.

## Current software verification

### Test suite

Run the complete unit and integration suite from the repository root:

```matlab
addpath(fullfile(pwd, 'scripts'));
results = runAllTests();
```

`runAllTests` runs every test under `tests`, including the tests that execute complete optimisation, benchmark and publication workflows; it is not the reduced subset used for the development verification above. Test results must be assessed from the returned `matlab.unittest.TestResult` array for the checked-out revision and execution environment. Unit and integration tests check implementation behaviour; they do not rerun or validate the retained inventory and BBOB numerical studies.

### RNG seed derivation

`RNGManager` uses `corrected-exact-v2` by default. It applies the documented rolling recurrence with bounded `uint64` arithmetic to the existing MATLAB character-code serialization, so the recurrence is deterministic and does not depend on inexact double-precision multiplication. `legacy-double-v1` preserves the former double-precision calculation only for forensic replay of historical runs; constructing a manager in that mode emits a warning because the historical calculation is affected by systematic seed collisions.

The derivation identity is recorded in replication and evaluation provenance and in archive compatibility metadata. Corrected-mode context batches fail when two contexts derive the same seed. In evaluation seed mode, an `EvaluationOracle` also fails if a later successful evaluation would reuse a seed already used by an earlier successful evaluation handled by that oracle. These safeguards report collisions; they do not alter seeds, identifiers, scenario keys, or protocol metadata. Scenario seed mode retains intentional sharing across evaluations.

The corrected derivation maps context definitions into a 32-bit seed space. A correct deterministic mapping into that finite space cannot guarantee collision freedom for arbitrary inputs or large studies. Studies that predeclare independent contexts should therefore perform and retain an explicit full-study collision preflight before empirical execution; runtime detection remains a safeguard rather than a universal collision-freedom guarantee.

### Finite-study RNG blocks

For a predeclared finite stochastic design, `RNGManager` also implements `SeedDerivationId="finite-study-block-v1"` with explicit `BlockStart`, `EvaluationIdBase`, `EvaluationCount`, and `ReplicationStride`. It requires evaluation seed mode and the specified fixed replication stride; unlike the default hash-based derivation, its seed arithmetic does not use `GlobalSeed` (which remains recorded provenance). The corresponding `sbso.rng.preflightFiniteStudyRNGBlocks` function validates the declared allocation and detects overlaps between independent `(StreamType, Seed)` intervals before execution; intentional sharing is not supported by this block-allocation protocol. This is **distinct** from `corrected-exact-v2` and historical `legacy-double-v1`.

`sbso.rng.preflightRNGSchedule` provides a separate schedule-based preflight for a declared collection of stochastic contexts. Use the mechanism appropriate to the study's actual manifest rather than treating the two preflights as interchangeable.

The corresponding runtime and preflight checks are safeguards for the
declared finite study. They do not establish statistical independence merely
from distinct replication identities, and they do not convert a finite seed
space into a universal collision-free construction for arbitrary studies.
The study-specific protocol, allocation bounds, RNG provenance, and
preflight outcome remain part of the reproducibility record.

### RNG archive compatibility

Archive compatibility treats `RNGProtocolId`, `SeedMode`, `SeedDerivationId`, `StreamType`, and `UseStreams` as parts of the declared random-number execution regime. Mandatory checks also cover exact decision identity and the recorded simulator, estimator, output mapping, and feasibility specification. Caller-supplied compatibility metadata or an explicit key cannot override these mandatory checks. Missing historical fields must not be reconstructed from current defaults; a pooling decision must not silently assume compatibility when required evidence is unavailable.

`GlobalSeed` is recorded provenance and contributes to hash-based seed schedules; it is not used in `finite-study-block-v1` seed arithmetic. It is not, by itself, an archive-compatibility key field. Distinct global seeds can provide additional disjoint Monte Carlo evidence under an otherwise identical declared regime, subject to recorded-context overlap checks and appropriate statistical assumptions.

An existing decision accepts another batch only when the implemented mandatory admission conditions hold; the archive also rejects detectable exact or partial recorded-context overlap when the requisite contexts are available. Compatible admitted batches are pooled from batch-level replication counts, sample means, and sample variances; this is **not** generic pooling of arbitrary estimator outputs. The public archive does not create an alternative compatible group at the same decision when admission fails. These checks do not establish complete simulator equivalence, identical distribution, independence, or universal collision freedom. Callers remain responsible for substantive assumptions that cannot be verified from recorded evidence; an explicit key does not waive any mandatory compatibility condition.

### Optimisation and validation RNG allocation

Optimisation and post-optimisation validation require a deliberate RNG relationship. A fresh `EvaluationOracle`, a separate `Problem`, different object identities, or different stage and seed labels do not by themselves establish disjoint random-number schedules or statistical independence. Studies requiring separate validation randomness must configure explicitly separated allocations or check that planned allocations do not overlap. Intentional common random numbers are a separate experimental design choice and should be reported as such.

### Post-optimisation validation integrity

`ValidationProtocol` uses a `Problem` supplied for validation (which need not be a different object) and its own replication allowance. It generates separate evaluation evidence without updating the completed solver's archive, trace, optimisation budget, recommendation, or solver state. For one recommendation selected before validation, the validation result assesses a fixed candidate. When validation estimates instead select among several shortlisted candidates, the selected objective estimate is selection-affected: its reported half-width describes that candidate individually and is not adjusted for selection. Further independent assessment is needed when the scientific claim requires an independent post-selection estimate. Neither workflow separation nor distinct recorded seeds alone proves independence.

### BBOB execution environment and source verification

The official BBOB Tier-C optimisation and validation entry points use Windows-specific absolute-path and containment conventions. This restriction applies to those workflows; it does not make the entire SBSO toolbox Windows-only. Cross-platform or bytewise numerical reproducibility is not claimed for these entry points.

Future official Tier-C optimisation execution additionally checks that the declared source commit equals the full Git `HEAD` of a clean checkout, with no staged, modified, or untracked files. The check is repeated when execution resumes, before evidence outputs are created or modified. This is a prospective execution-time safeguard; it does not independently authenticate the Git provenance of previously retained evidence.

### Common workflow verification

The noisy-quadratic conformance runner executes the common optimisation and separate-validation workflow for all four solvers:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
addpath(fullfile(pwd, 'examples', 'noisyQuadratic'));
conformance = run_noisy_quadratic_common_workflow_conformance();
```

This is software-conformance evidence for evaluation mediation, budget and archive accounting, validation separation, and normalised in-memory records. The associated [conformance](../tests/integration/testNoisyQuadraticCommonWorkflowConformance.m) and [export reconstruction](../tests/integration/testNoisyQuadraticCommonWorkflowConformanceExport.m) integration tests exercise those contracts. The executions are not empirical macro-replications and do not rank solver performance.

### Inventory study and external reference check

The [`inventorySS` example](../examples/inventorySS/README.md) implements the finite-horizon constrained integer `(s,S)` application. The study reported in the associated article comprises **20 RandomSearch and 20 ABS optimisation runs**, **40 separately assessed recommendations**, **10,000 optimisation replications**, and **8,000 validation replications**. All 40 recommendations were estimated feasible during optimisation; fresh validation classified 38 as feasible and reclassified 2. Validated costs are compared between solvers as unpaired samples, because the runs do not share random numbers across solvers. The benchmark export also tabulates index-matched RS--ABS differences (18 of 20 pairs with both recommendations validation-feasible); equal run indices are identifiers only, so these differences are descriptive and do not support paired inference. The study was executed with development revision `1a0de46`; the public example is the curated release of that code.

A separate external numerical-consistency workflow evaluates **three fixed policies with ten replications per policy**. It is not an optimiser run, a statistical equivalence test, or simulation-model validation. The study records are retained as the bundles `SBSO-inventorySS-benchmark-v1` and `SBSO-inventorySS-published-reference-v1`, each with machine-readable evidence and checksums. They are retained outside this repository; this repository does not provide access to them.

For publication checks, read the retained evidence and its manifests, then use existing reporting/export helpers. Their outputs are derived artifacts, not new simulation evidence. Do not rerun the finite-budget study simply to regenerate a table or figure.

### BBOB-Noisy Tier-C workflow

The public
[`examples/bbobNoisy`](../examples/bbobNoisy/README.md) directory contains
the source implementation and retained tests for the frozen finite-budget
Tier-C workflow. The workflow separates optimisation, recommendation
extraction, post-optimisation validation, and read-only reporting.

The BBOB study design reported in the associated article has eight functions, six dimensions, five structural instances, three optimisation macroreplications per instance, and four solvers: **2,880 optimisation runs** and **1,228,800 accounted optimisation replications**. Each endpoint recommendation is assessed using **8,192 fresh validation replications** (2,880 records). A predefined four-function/three-dimension longitudinal subset has **1,440 intermediate validation records** at 4,096 replications each. Total validation effort is **4,320 records** and **29,491,200 replications**. The 100% checkpoint reuses its endpoint assessment, rather than generating another endpoint record.

For reporting, macroreplication objective gaps are averaged **within structural instance**, then the five instance means are equally weighted. The structural-instance range is descriptive, **not** a confidence interval. The comparisons are within function--dimension conditions and do not support a global solver ranking, cross-solver stochastic pairing, or convergence-rate claim.

The repository contains the Tier-C protocol, optimisation and validation manifests, record validators, evidence-audit functions and read-only reporting utilities. The study was executed with development revision `43dc6c3`; the public workflow is the curated release of that code, and its solver settings coincide with those used in the study. The retained records form a versioned evidence package, kept outside this repository, containing the optimisation and validation manifests, the ledgers `D2.14_FINAL_optimisation_evidence_ledger.csv` and `D2.15_FINAL_validation_evidence_ledger.csv`, derived reporting summaries and checksums. This repository does not provide access to the package. Where the records are available, verify the package manifest and checksums before deriving tables or figures from them. No fresh optimisation, simulation, or validation is necessary for read-only reporting from completed evidence.

### ArchiveBandSearch

`ArchiveBandSearch` ranks candidates with heuristic spatial quantities computed from the pooled archive records. Its Lipschitz-type constants and bands are ranking scores under Monte Carlo noise; they are not certified bounds or statistical confidence bounds, and objective half-widths are not propagated into them. Constraint half-widths can influence acquisition indirectly: under an uncertainty-aware feasibility rule they enter the recorded constraint violations, which the solver's violation scores use.

## Verification and reproducibility boundaries

| Activity | What it can establish | What it does not establish |
| --- | --- | --- |
| Unit/integration tests | Behaviour of tested interfaces on a specified source revision and environment. | Absence of all defects or correctness of arbitrary simulators. |
| Noisy-quadratic conformance | Four-solver execution and separate validation across shared interfaces. | Empirical solver-performance ranking. |
| Stochastic run replay | Conditional reconstruction of recorded RNG setup and workflow configuration. | Identical output after changes in hidden simulator state, software, or execution environment. |
| Frozen evidence audit | Record completeness, consistency with manifests, provenance, and expected counts. | Independence or exact stochastic feasibility. |
| Read-only publication reporting | Tables and figures derived from existing validation records. | New optimisation or validation evidence. |

For a reproducibility claim, retain the exact Git revision, MATLAB/toolbox environment, problem and solver configuration, study manifests, recorded RNG protocol, optimisation evidence, separate validation evidence, and artifact integrity information. A regression pass does not validate a real-world simulation model. Post-optimisation validation is a **fresh finite-sample reassessment of recommendations**, not conventional simulation-model validation. No available evidence justifies deterministic optimality, exact convergence, or universal solver superiority.
