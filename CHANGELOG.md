# Changelog

All notable changes to the SBSO MATLAB Toolbox are documented in this file.
Versions follow [Semantic Versioning](https://semver.org/). This changelog
describes the software and its documentation, not versions of the associated
scientific article.

## [1.0.1] - 2026-12-19

Archived on Zenodo: [10.5281/zenodo.25401558](https://doi.org/10.5281/zenodo.25401558).
GitHub Release: [v1.0.1](https://github.com/EhsanPouryousefzadeh/SBSO/releases/tag/v1.0.1).

### Added

- Standalone executable tutorial for user-defined stochastic simulation
  optimisation (`examples/gettingStarted`): a replication-level simulator,
  finite-budget random search and separate post-optimisation validation.
- SBSO project logo (`SBSO_logo.png`).

### Changed

- The MATLAB toolbox (`SBSO-1.0.1.mltbx`) includes the tutorial and the logo.
- The README and the Getting Started guide introduce the tutorial.

## [1.0.0] - 2026-12-18

First official release.

Archived on Zenodo: [10.5281/zenodo.25389200](https://doi.org/10.5281/zenodo.25389200).
GitHub Release: [v1.0.0](https://github.com/EhsanPouryousefzadeh/SBSO/releases/tag/v1.0.0).

### Framework

- Oracle-mediated Monte Carlo evaluation through `sbso.core.EvaluationOracle`:
  simulator execution, objective and constraint mapping, estimation,
  feasibility assessment and recording of replication contexts.
- Monte Carlo estimation with Student-t confidence half-widths
  (`MeanEstimator`, computed with `betaincinv`).
- Decision-level evaluation archive with admission-controlled accumulation:
  batches are pooled only under exact decision identity and matching
  structured mandatory compatibility fields (simulator, estimator, output
  mappings, random-number regime and feasibility specification, including
  thresholds for constrained batches), and detectable overlap of recorded
  replication contexts is rejected.
- Stochastic constraints in residual form g(x) <= 0 with point-estimate and
  uncertainty-aware feasibility rules (`FeasibilityAudit`).
- Replication-based budget accounting through `BudgetController`.
- Controlled random numbers through `RNGManager` and `ReplicationContext`:
  exact `corrected-exact-v2` seed derivation by default, warning-labelled
  `legacy-double-v1` for historical replay, evaluation and scenario seed
  modes, fail-only seed-collision safeguards, finite-study RNG block
  allocation, and schedule and block preflight checks.
- Separate post-optimisation validation through `ValidationProtocol` and
  `ValidationResult`, with retained per-candidate evaluation evidence and
  explicit errors for malformed or inaccessible candidate sources.
- Bounded continuous (`BoxSpace`) and integer (`IntegerBoxSpace`) decision
  spaces, including singleton integer coordinates and exact lattice identity.
- File-integrity verification (`sbso.internal.verifyFileIntegrity`).

### Solvers

- `RandomSearch` and `ArchiveBandSearch` for continuous or integer boxes,
  minimisation or maximisation, with stochastic constraints.
- `SPSA` and `GaussianProcessBO` (MathWorks `bayesopt` backend) for
  continuous boxes and minimisation.
- Common `sbso.core.Solver` contract for integrating further solvers.

### Examples

- Noisy-quadratic optimisation and validation workflows for each solver, and a
  four-solver workflow-conformance check.
- Periodic-review (s,S) inventory problem with integer decisions and a
  stochastic service constraint, a RandomSearch–ArchiveBandSearch benchmark
  with separate validation, a fixed-policy comparison with published values,
  and deterministic publication reporting.
- Noisy BBOB problems, four solver workflows, and the finite-budget Tier-C
  study protocol with manifests, recommendation extraction, separate
  validation, record checks, evidence audits, read-only reporting and a
  source-revision check for official runs.

### Tests and documentation

- Unit and integration tests, run with `scripts/runAllTests.m` from a Git
  clone.
- README, Getting Started guide (including stochastic constraints and solver
  integration), reproducibility guide and example documentation.
- Installation as a MATLAB toolbox (`SBSO-1.0.0.mltbx`) or from a Git clone.
