# Changelog

All notable public changes to the SBSO MATLAB Toolbox are documented in this file.
This changelog describes repository software and documentation, not versions
of the associated scientific manuscript.

## Unreleased

### Changed

- Archive admission now requires exact decision identity and structured
  mandatory compatibility fields (simulator, estimator, output mappings,
  random-number regime and feasibility specification, including thresholds
  for constrained batches) instead of equality of a serialised key.
- A single-row observation is interpreted as one replication with several
  outputs.
- Finite-sample half-widths always use Student-t quantiles (computed with
  `betaincinv`); the normal-quantile fallback was removed.
- `ArchiveBandSearch` counts replications per decision using exact decision
  keys.
- `ValidationProtocol` raises errors for malformed or inaccessible candidate
  sources and inconsistent candidate dimensions.

### Added

- File-integrity verification (`sbso.internal.verifyFileIntegrity`) and a
  source-revision check for official BBOB Tier-C runs
  (`verifyBBOBNoisyOfficialSource`).
- Tests for archive evidence and feasibility compatibility, file integrity,
  validation candidate handling and the Tier-C source-revision check.

### Documentation

- Revised the README and Getting Started guide; added guidance on stochastic
  constraints and on integrating a new solver.
- Recorded the verification history of the corrections and the development
  revisions used for the inventory and BBOB studies.
- Aligned the inventory documentation with the unpaired comparison of
  validated costs.

## Public source snapshot (unversioned)

The entries below describe functionality present in repository revision
`457b1d2423cddff1132965cf9ed00945c37fbc76`. These features are
already implemented in that source snapshot; this heading does not imply
a tagged software release or release date.

### Changed

- Retained complete per-candidate validation `EvaluationResult` evidence in
  `ValidationResult` for auditable post-optimisation validation reporting.

- Made exact bounded `corrected-exact-v2` RNG seed derivation the default while retaining warning-labelled `legacy-double-v1` for historical replay.
- Added fail-only seed-collision safeguards across corrected context batches and successive successful oracle evaluations in evaluation seed mode.
- Added seed-derivation provenance to replication, evaluation, and archive compatibility metadata.
- Made stream generator type and stream-delivery mode explicit archive compatibility fields while retaining global seed as non-key provenance.
- Enforced real-valued decision coordinates, mapped responses, estimation inputs, feasibility quantities, and public statistical summaries.
- Added finite-study RNG block allocation and preflight support for explicitly
  bounded stochastic studies, with corresponding oracle-side seed-reuse
  safeguards and provenance handling.

- Extended `GaussianProcessBO` to retain contemporaneous historical
  recommendation information required by checkpoint-based workflow
  reconstruction.

### Added

- MATLAB research-software framework for stochastic black-box simulation optimisation.
- Oracle-mediated Monte Carlo evaluation through `EvaluationOracle`.
- Monte Carlo estimation and uncertainty summaries for stochastic evaluations.
- Explicit simulation-budget accounting through `BudgetController`.
- Decision-level evaluation archives with compatibility checks and pooled summaries.
- Recorded-context overlap detection for Oracle-produced stochastic evidence before archive pooling.
- Separate post-optimisation validation through `ValidationProtocol` and `ValidationResult`.
- Recorded RNG and replication-context construction with conditional replay and provenance.
- Continuous bounded decision-space support through `BoxSpace`.
- Bounded integer decision-space support through `IntegerBoxSpace`, including singleton coordinates, exact lattice identity, uniform inclusive sampling, and normalized encoding.
- `RandomSearch`.
- `ArchiveBandSearch`.
- `SPSA`.
- `GaussianProcessBO`.
- Verified `IntegerBoxSpace` compatibility for `RandomSearch` and `ArchiveBandSearch`; ArchiveBandSearch uses exact global and local lattice sampling and exact integer identity while retaining its existing constraint and feasibility semantics.
- Solver-specific noisy-quadratic optimisation and validation examples.
- Common four-solver workflow-conformance example.
- Periodic-review inventory example with integer constrained optimisation,
  separate post-optimisation validation, and a controlled
  RandomSearch--ArchiveBandSearch benchmark.
- Fixed-policy published-reference consistency and deterministic publication
  reporting workflows for separately maintained inventory evidence.
- Unit and integration tests.
- Public reproducibility documentation.
- Noisy BBOB problem construction, stochastic observation laws, and
  four solver-specific integration workflows.

- Frozen BBOB-Noisy Tier-C protocol, optimisation and validation manifests,
  finite-budget execution workflows, recommendation extraction, record
  validation, evidence audits, and read-only endpoint/progress reporting
  utilities.

- Unit and integration coverage for finite-study RNG handling, noisy BBOB
  construction and solver compatibility, and the Tier-C workflow.

### Fixed

- Corrected `EvaluationBatch` feasibility-result handling so accessor failures
  are no longer silently treated as feasible or as zero violation; added
  regression coverage for this behaviour.

### Removed

- Removed the experimental `UncertaintyAwareLipschitzBandSearch` (UALBS)
  implementation, its focused study workflows, and UALBS-specific tests from
  the public source tree. UALBS is not among the four included public solvers.
