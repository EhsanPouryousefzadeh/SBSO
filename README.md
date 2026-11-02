# SBSO MATLAB Toolbox

**SBSO (Stochastic Black-Box Simulation Optimisation)** is a MATLAB research-software framework for finite-budget stochastic black-box simulation optimisation. It makes the different roles of finite Monte Carlo evidence explicit, from stochastic evaluation and estimation through compatible accumulation, solver-specific search, provisional recommendation, separate post-optimisation validation, and reporting.

Objective values and, where configured, stochastic constraints are estimated from simulation output rather than observed exactly. SBSO provides common evidence-handling infrastructure while leaving candidate generation, search updates, and recommendation rules to individual solvers. The framework does not prescribe a universally preferable optimisation algorithm.

## Evidence lifecycle and architecture

```text
During optimisation (repeated under the budget):
  solver chooses candidate -> EvaluationOracle -> EvaluationResult
  -> compatible archive accumulation where applicable
  -> solver state update and provisional recommendation
  (effort accounting and stochastic provenance are recorded)

After optimisation:
  ValidationProtocol -> fresh evaluation evidence -> reporting
  (no feedback into the completed search)
```

`sbso.core.EvaluationOracle` mediates stochastic evaluations for the included solvers, coordinating simulator execution, output mapping, Monte Carlo estimation, feasibility assessment, and replication-context construction. The architecture distinguishes individual evaluation batches from pooled archive records and records simulation-effort and random-number provenance. The `Problem` object describes the configured problem; the optimisation archive, trace, budget state, solver result, and validation evidence are runtime information rather than fields of that static definition.

## Implemented solvers and supported scope

SBSO provides four implemented solvers and two bounded decision-space classes: `sbso.space.BoxSpace` (continuous) and `sbso.space.IntegerBoxSpace` (integer, including singleton coordinates).

| Solver | Decision space and objective sense | Stochastic constraints | Implementation and recommendation boundary |
| --- | --- | --- | --- |
| `RandomSearch` | Continuous or integer box; minimisation or maximisation | Supported | Random proposals and oracle-mediated fixed-replication evaluations; recommendation selected from evaluated archive evidence. Constraints affect feasibility and recommendation, not proposal generation. |
| `ArchiveBandSearch` (ABS) | Continuous or integer box; minimisation or maximisation | Supported | Archive-guided candidate generation using compatible pooled evidence; recommendation selected from evaluated archive evidence. Spatial acquisition quantities are heuristic under Monte Carlo noise. |
| `SPSA` | Continuous `BoxSpace`; minimisation | Not supported | Two oracle-mediated perturbation evaluations per stochastic-approximation step; evaluation-based simulation seeding required. The returned final iterate is not necessarily evaluated at that exact point. |
| `GaussianProcessBO` | Continuous `BoxSpace`; minimisation | Not supported | Integrates MathWorks `bayesopt`; evaluation-based, stream-controlled simulation RNG required. Returns a visited/evaluated point; SBSO's candidate-specific Monte Carlo uncertainty is not passed to `bayesopt` as an observation-noise input. |

`GaussianProcessBO` requires **Statistics and Machine Learning Toolbox** for `bayesopt`. It is an integration with the MathWorks backend, not an SBSO-native Gaussian-process optimiser. Other solver-specific requirements are documented in the corresponding source and examples.

ABS is a **researcher-defined solver-integration case study**: it demonstrates how accumulated SBSO evidence can inform an independently specified acquisition and candidate-generation mechanism. Its archive-derived spatial parameters and bands are not certified Lipschitz constants, confidence intervals, or deterministic bounds on the unknown expected objective. Integer ABS proposals use direct lattice sampling, including within the intersected local integer box; a `no-eligible-candidate` termination is not proof of exhaustive search.

## Installation

Clone or download the repository, open MATLAB in its root directory, and run:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
```

A formal minimum MATLAB version has not been established. The retained reference regression was executed with **MATLAB R2026a Update 4**; this is a tested environment, not a minimum-version requirement. See [Reproducibility](docs/REPRODUCIBILITY.md) for environment, RNG, and verification qualifications.

## Quick start: optimisation followed by validation

New to SBSO? Follow the [step-by-step Getting Started guide](docs/GETTING_STARTED.md) to run your first stochastic optimisation, assess the recommendation using separate post-optimisation validation, and connect your own simulation model.

The noisy-quadratic example performs a `RandomSearch` optimisation and then evaluates its recommendation using separate post-optimisation evidence:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
addpath(fullfile(pwd, 'examples', 'noisyQuadratic'));
workflow = run_noisy_quadratic_random_search_validation();
```

Inspect the resulting optimisation and validation summaries:

```matlab
workflow.optimisation.solverResult.toTable()
workflow.validationResult.toTable()
```

See the [example entry point](examples/noisyQuadratic/run_noisy_quadratic_random_search_validation.m) for options, including validation of an archive shortlist rather than only the provisional incumbent. The example generates new stochastic evaluations; it is not a reproduction of the manuscript's frozen empirical studies.

## Archive compatibility and separate validation

Archive accumulation is **conditional**, not automatic whenever decisions have the same coordinates. Admission requires exact decision identity and compatibility of the recorded simulator, estimator, output mapping, RNG regime, and feasibility specification. Caller-supplied compatibility keys may provide additional grouping information but **cannot override mandatory evidence-compatibility checks**. Incompatible or insufficiently documented batches must not be silently pooled. Admitted batches contribute via replication counts, sample means, and sample variances, with feasibility recomputed where applicable. When replication contexts are retained, detectable overlap of recorded stochastic evidence is rejected.

These checks do **not** establish complete simulator equivalence, identical distribution, or statistical independence. Hidden simulator state and missing replication contexts may limit what the archive can verify.

`sbso.validation.ValidationProtocol` generates fresh stochastic assessment evidence for a completed recommendation or supported candidate set under a **separate validation-replication allowance**. It creates its evaluation oracle from the `Problem` supplied for validation; this need not be a different `Problem` object. Validation evidence does not update or resume the completed optimisation search, archive, trace, budget, or provisional recommendation. Separate evidence stages alone do not guarantee statistically independent samples, and selecting among candidates using their validation evidence can introduce finite-sample selection effects.

## Examples and empirical-study materials

- [**noisyQuadratic**](examples/noisyQuadratic): solver-specific optimisation/validation examples and a four-solver workflow-conformance check. These exercise software responsibilities; they are not comparative performance evidence.
- [**inventorySS**](examples/inventorySS/README.md): constrained integer inventory workflows, a descriptive RandomSearch--ArchiveBandSearch study, and a fixed-policy numerical-consistency comparison with published values. The manuscript reports **40 optimisation-time estimated-feasible recommendations** and **38 validation-time feasible classifications**. Index-matched RS--ABS runs are **not paired stochastic observations** or a cross-solver common-random-number experiment.
- [**bbobNoisy**](examples/bbobNoisy/README.md): noisy BBOB problem implementations, four solver-integration examples, and the frozen finite-budget Tier-C workflow for optimisation, separate validation, evidence auditing, and read-only reporting. The retained Tier-C study comprises **2,880 optimisation runs** and **4,320 validation records**, with descriptive results under its specified protocol.

**Source code is not the retained empirical evidence.** The manuscript's frozen study outputs, validation records, reporting summaries, and publication derivatives are maintained separately from this repository checkout. Having an example or reporting script available does not establish that a particular empirical run was reproduced. See the example documentation and [Reproducibility](docs/REPRODUCIBILITY.md) for the distinction between running workflows and checking retained evidence.

## Tests and reproducibility

Run the unit and integration tests from the repository root:

```matlab
addpath(fullfile(pwd, 'scripts'));
results = runAllTests();
```

Inspect the returned `matlab.unittest.TestResult` array for the **revision and environment actually executed**. The retained reference regression for commit **`457b1d2423cddff1132965cf9ed00945c37fbc76`** recorded **740 passed, 0 failed, and 0 incomplete tests** under MATLAB R2026a Update 4. This historical result is not a claim that tests have been rerun for subsequent revisions.

The [reproducibility guide](docs/REPRODUCIBILITY.md) documents RNG seed derivation and provenance, archive and validation safeguards, conformance tests, and the distinction between source workflows, separately retained empirical evidence, and read-only publication reporting.

## Scope and scientific interpretation

SBSO supplies executable infrastructure for finite-budget stochastic simulation optimisation; it does not remove Monte Carlo uncertainty. Optimisation-time estimates and fresh validation-time classifications are finite-sample evidence, not exact expected values or feasibility certificates. Compatibility checks and recorded seeds do not, by themselves, prove independence or full replay equivalence under changed execution conditions.

No deterministic global-optimality, convergence, certified Lipschitz-bound, or universal solver-superiority guarantee is claimed. Common interfaces do not mean every solver supports the same decision spaces, stochastic constraints, or RNG modes.

## Citation and licence

For academic use, cite the software using [`CITATION.cff`](CITATION.cff). The repository is distributed under the [BSD 3-Clause License](LICENSE).
