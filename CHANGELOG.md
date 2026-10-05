# Changelog

All notable public changes to the SBSO MATLAB Toolbox are documented in this file.

## Unreleased

### Changed

- Retained complete per-candidate validation `EvaluationResult` evidence in
  `ValidationResult` for auditable post-optimisation validation reporting.

- Made exact bounded `corrected-exact-v2` RNG seed derivation the default while retaining warning-labelled `legacy-double-v1` for historical replay.
- Added fail-only seed-collision safeguards across corrected context batches and successful independent evaluations.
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
- Reproducible RNG and replication-context handling.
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
