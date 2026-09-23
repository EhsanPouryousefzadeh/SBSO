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
- Disabled new execution through the historical official focused-study v1 runner while retaining read-only evidence workflows.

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
- `UncertaintyAwareLipschitzBandSearch`.
- Verified `IntegerBoxSpace` compatibility for `RandomSearch` and `ArchiveBandSearch`; ArchiveBandSearch uses exact global and local lattice sampling and exact integer identity while retaining its existing constraint and feasibility semantics.
- Verified `IntegerBoxSpace` compatibility for `UncertaintyAwareLipschitzBandSearch` within its existing unconstrained scalar-objective minimisation scope.
- Solver-specific noisy-quadratic optimisation and validation examples.
- Common five-solver workflow-conformance example.
- Periodic-review inventory example with integer constrained optimisation,
  separate post-optimisation validation, and a controlled
  RandomSearch--ArchiveBandSearch benchmark.
- Fixed-policy published-reference consistency and deterministic publication
  reporting workflows for separately maintained inventory evidence.
- Focused ABS--UALBS study definitions and read-only evidence aggregation/reconstruction workflow.
- Unit and integration tests.
- Public reproducibility documentation.

### Distribution

- Archived focused-study results and derived evidence are distributed separately from the source repository and are not required for normal toolbox use.
