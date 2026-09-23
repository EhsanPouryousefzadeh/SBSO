# SBSO MATLAB Toolbox

SBSO is a MATLAB research-software framework for stochastic black-box simulation optimisation. It provides a common workflow for Monte Carlo evaluation, uncertainty summaries, evaluation archives, simulation-budget accounting, solver execution, and separate post-optimisation validation.

## Overview

Objective values, and constraint quantities where configured, are estimated from stochastic simulation rather than assumed to be directly available. Evaluations pass through `sbso.core.EvaluationOracle`, which coordinates simulation, estimation, feasibility assessment, and replication context. Monte Carlo estimates, uncertainty summaries, and evaluation metadata are retained in the result and archive structures.

Optimisation-time estimates are search information rather than final performance claims. The standard SBSO workflow supports a separate post-optimisation validation stage using fresh simulation evaluations that do not feed back into the completed search. RNG managers, replication contexts, seeds, and result metadata support reproducible and auditable execution.

## Core workflow

```text
simulation black box
  -> EvaluationOracle
  -> Monte Carlo estimation and uncertainty summaries
  -> archive and simulation-budget accounting
  -> optimisation
  -> provisional recommendation
  -> separate post-optimisation validation
  -> reporting
```

In the supported architecture, solvers obtain simulation evaluations through `EvaluationOracle` rather than calling simulators directly. Solver state, archive state, trace information, budget state, and validation outputs are runtime/result objects rather than static problem definition.

## Implemented solvers

The current public release includes:

- `RandomSearch`
- `ArchiveBandSearch`
- `SPSA`
- `GaussianProcessBO`
- `UncertaintyAwareLipschitzBandSearch`

Solver capabilities are heterogeneous; objective direction, constraint support, RNG requirements, and other restrictions are solver-specific. `GaussianProcessBO` wraps MathWorks `bayesopt` and requires Statistics and Machine Learning Toolbox.

The public decision-space implementations are:

- `BoxSpace` for bounded continuous decisions.
- `IntegerBoxSpace` for bounded integer decisions, including fixed singleton coordinates.

Verified solver/decision-space capabilities are:

| Solver | Verified decision spaces and scope |
| --- | --- |
| `RandomSearch` | `BoxSpace` and `IntegerBoxSpace` |
| `ArchiveBandSearch` | `BoxSpace` and `IntegerBoxSpace`, including its existing stochastic-constraint and feasibility path |
| `SPSA` | `BoxSpace` only |
| `GaussianProcessBO` | `BoxSpace` only |
| `UncertaintyAwareLipschitzBandSearch` | `BoxSpace` and `IntegerBoxSpace` for its existing unconstrained scalar-objective minimisation scope |

For `IntegerBoxSpace`, `ArchiveBandSearch` uses exact uniform lattice sampling for global proposals, exact uniform lattice sampling over the intersected local integer box, and exact lattice identity. Its `no-eligible-candidate` status means that no eligible candidate was generated within the configured attempts; it is not a certificate of exhaustive lattice search.

Integer decision support does not create new solver constraint capabilities. `ArchiveBandSearch` reuses its existing stochastic-constraint and feasibility path unchanged for integer decisions. `UncertaintyAwareLipschitzBandSearch` continues to reject constrained problems and uses fixed complete Monte Carlo evaluation batches.

## Installation

Clone or download the repository, start MATLAB in the repository root, and run:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
```

A formal minimum MATLAB release has not been established. See [Reproducibility](docs/REPRODUCIBILITY.md) for the recorded reference environment used by the archived focused study.

## Quick start

Run the noisy-quadratic `RandomSearch` workflow with separate post-optimisation validation:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
addpath(fullfile(pwd, 'examples', 'noisyQuadratic'));
workflow = run_noisy_quadratic_random_search_validation();
```

Inspect optimisation and validation summaries:

```matlab
workflow.optimisation.solverResult.toTable()
workflow.validationResult.toTable()
```

See [run_noisy_quadratic_random_search_validation.m](examples/noisyQuadratic/run_noisy_quadratic_random_search_validation.m) for configuration options and access to archive, trace, solver, and validation records.

## Post-optimisation validation

Validation re-evaluates selected candidate decisions after optimisation using a separate validation problem and validation replication allowance. Validation observations are not fed back into the optimisation archive, trace, budget, or search decisions.

This separation is important when reporting stochastic optimisation results: optimisation-time estimates guide the search, while validation-time estimates provide fresh post-search evidence for the selected candidate or shortlist.

## Archive integrity

For Oracle-produced batches with recorded replication contexts, the archive checks evaluation-regime compatibility before pooling and rejects detected exact or partial overlap of recorded stochastic evidence. Valid disjoint compatible batches can be pooled at the decision-record level.

These checks are software-integrity and provenance safeguards. Distinct recorded identities do not by themselves establish statistical independence, and legacy or manually constructed batches without recorded replication contexts cannot be universally overlap-checked.

## Examples

The [noisyQuadratic](examples/noisyQuadratic) example provides solver-specific optimisation and validation workflows and a common five-solver conformance workflow.

The [inventorySS](examples/inventorySS/README.md) example is an integer constrained stochastic inventory application with separate optimisation and validation workflows, a controlled RandomSearch--ArchiveBandSearch benchmark, and a literature-grounded external fixed-policy consistency check.

The [ualbsFocusedStudy](examples/ualbsFocusedStudy) example contains the focused ABS--UALBS study definitions and read-only aggregation/reconstruction code. The archived empirical and derived evidence used for the study is intentionally distributed separately from the source repository and is not required for normal toolbox use.

## Testing

Run the unit and integration test suite from the repository root:

```matlab
addpath(fullfile(pwd, 'scripts'));
results = runAllTests();
```

Assess the returned `matlab.unittest.TestResult` array for the checked-out revision and execution environment.

## Reproducibility

Software-conformance checks, historical study provenance, external evidence-package requirements, and read-only reconstruction of the archived scientific tables are documented in [docs/REPRODUCIBILITY.md](docs/REPRODUCIBILITY.md).

The external study evidence package is not required to install or use SBSO.

## Scope and interpretation

The current public release provides scalar-objective stochastic simulation optimisation with bounded continuous decision support through `BoxSpace` and bounded integer decision support through `IntegerBoxSpace`. It includes function-based stochastic simulators, sample-mean estimation, explicit evaluation archives and simulation-budget accounting, the five solvers listed above, and separate post-optimisation validation. Decision-space compatibility, constraint handling, and other capabilities are solver-specific as listed above.

Simulation-based estimates remain subject to Monte Carlo uncertainty. SBSO does not claim deterministic global optimality, exact convergence, certified deterministic Lipschitz bounds, or universal solver superiority. Archive-based Lipschitz quantities and band scores used by the archive-search methods are heuristic acquisition quantities under Monte Carlo noise, not certified bounds or confidence statements.

The public release intentionally omits scaffold-only or unimplemented extension components.

## Citation

If you use SBSO in academic or research work, please cite the software using the metadata in [`CITATION.cff`](CITATION.cff).

## License

SBSO is distributed under the [BSD 3-Clause License](LICENSE).
