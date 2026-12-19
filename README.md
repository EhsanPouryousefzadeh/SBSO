# SBSO MATLAB Toolbox

<p align="center">
  <img src="SBSO_logo.png" alt="SBSO logo" width="600">
</p>

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.25389199.svg)](https://doi.org/10.5281/zenodo.25389199)

SBSO (Stochastic Black-Box Simulation Optimisation) is a MATLAB framework for optimising stochastic simulation models under a finite simulation budget. Current version: 1.0.1.

In simulation optimisation, the objective and any constraints of a candidate decision are known only through Monte Carlo estimates. The same simulation output may be used to evaluate a candidate, pooled with earlier output at that candidate, used to guide the search, and used to choose the final recommendation. SBSO gives each of these roles an explicit place in the software. It also assesses the recommendation afterwards with fresh simulation output that never returns to the search. This evidence lifecycle is shared by every solver in the toolbox, so results from different solvers can be reported on the same basis.

## Main capabilities

- **Oracle-mediated evaluation.** Solvers reach the simulator only through `sbso.core.EvaluationOracle`. The oracle runs the replications, maps outputs to objective and constraint responses, estimates means and confidence half-widths, assesses feasibility and records the random-number context of every replication.
- **Admission-controlled accumulation.** Repeated evaluations of a decision are pooled only when they describe the same evidence. Pooling requires exact decision identity, the same recorded simulator, estimator, output mappings, random-number regime and feasibility specification, and, where replication contexts are retained, no overlapping replications. Incompatible batches are rejected rather than silently merged.
- **Stochastic constraints.** Constraints are written as residuals g(x) ≤ 0 and assessed under a point-estimate or an uncertainty-aware rule (`sbso.constraints.FeasibilityAudit`).
- **Replication-based budget accounting.** Optimisation effort is counted in simulation replications by `sbso.budget.BudgetController`. Post-optimisation validation draws on its own allowance.
- **Controlled random numbers.** `sbso.rng.RNGManager` derives a seed for every replication from recorded identifiers and records it in the replication context; when `UseStreams` is true (the default) it also constructs a `RandStream` from that seed. It supports evaluation and scenario seed modes, raises an error when it detects seed reuse, and provides preflight checks for predeclared study designs.
- **Separate validation.** `sbso.validation.ValidationProtocol` re-evaluates a recommendation, or a shortlist of candidates, with fresh replications. It leaves the completed optimisation result unchanged.
- **Continuous and integer decisions.** Bounded continuous (`sbso.space.BoxSpace`) and integer (`sbso.space.IntegerBoxSpace`) decision spaces are supported.

## Solvers

| Solver | Decision space | Objective | Stochastic constraints | Recommendation |
| --- | --- | --- | --- | --- |
| `sbso.algorithms.RandomSearch` | Continuous or integer box | Minimise or maximise | Supported | Best evaluated archive record |
| `sbso.algorithms.ArchiveBandSearch` (ABS) | Continuous or integer box | Minimise or maximise | Supported | Best evaluated archive record |
| `sbso.algorithms.SPSA` | Continuous box | Minimise | Not supported | Final iterate, which need not have been evaluated itself |
| `sbso.algorithms.GaussianProcessBO` | Continuous box | Minimise | Not supported | Visited point returned by `bayesopt` (`bestPoint`), with its archive record |

ArchiveBandSearch was developed on SBSO as an example of an archive-driven method. It ranks candidates using the pooled archive records, so accumulated evidence is the input to its search. Its Lipschitz-type envelope and band quantities are heuristic ranking scores computed from noisy estimates; they are not certified bounds. `GaussianProcessBO` integrates MathWorks `bayesopt` and requires the Statistics and Machine Learning Toolbox.

New solvers can be added by subclassing `sbso.core.Solver` (see [Getting Started, Section 12](docs/GETTING_STARTED.md#12-integrate-your-own-solver)).

## Requirements

- MATLAB R2026a or later. The core toolbox needs no other MathWorks product.
- Optional, for specific features only:
  - Statistics and Machine Learning Toolbox, for `GaussianProcessBO`;
  - Parallel Computing Toolbox, for the parallel BBOB Tier-C runners.

SBSO is plain MATLAB code with no compiled components. The recorded verification of SBSO was performed on Windows with MATLAB R2026a (see [Verification](#verification)). It can also be installed on Linux, macOS and MATLAB Online, which have not been verified for this release. The official BBOB Tier-C entry points require Windows.

## Installation

### MATLAB toolbox

Download [`SBSO-1.0.1.mltbx`](https://github.com/EhsanPouryousefzadeh/SBSO/releases/download/v1.0.1/SBSO-1.0.1.mltbx) from the [v1.0.1 GitHub Release](https://github.com/EhsanPouryousefzadeh/SBSO/releases/tag/v1.0.1) (SHA-256 `AE3752C2DC83C82BF32697EED02148958DAB38408CCFB7407AB7BCEF2509D620`) and open it in MATLAB, or run:

```matlab
matlab.addons.install('SBSO-1.0.1.mltbx');
```

Installation adds the SBSO `src` folder to the MATLAB path; no setup script is needed. The toolbox contains the source, the examples, including the executable [Getting Started example](examples/gettingStarted/README.md), and the documentation. The test suite and the `scripts` folder are distributed only with the source repository. To uninstall, use the Add-On Manager.

The previous release, [`SBSO-1.0.0.mltbx`](https://github.com/EhsanPouryousefzadeh/SBSO/releases/download/v1.0.0/SBSO-1.0.0.mltbx), remains available from the [v1.0.0 GitHub Release](https://github.com/EhsanPouryousefzadeh/SBSO/releases/tag/v1.0.0) (SHA-256 `B7370A4E617E8B6E0CEEBA882E973F62A343D60643FA4EBB5BF22F267B3EFD03`).

### Git clone

Clone the repository, start MATLAB in the repository root, and run:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
```

`setupPath` adds the `src` folder to the MATLAB path. Use a clone to run the test suite and the official study workflows: the inventory benchmark and published-reference check, and the BBOB Tier-C study. These workflows record or check the Git state of the checkout. The Tier-C entry points require Windows.

### Locating the examples

With either installation, this finds the SBSO folder and adds an example to the path:

```matlab
sbsoRoot = fileparts(fileparts(fileparts(fileparts(which('sbso.core.Problem')))));
addpath(fullfile(sbsoRoot, 'examples', 'noisyQuadratic'));
```

## Quick start

This example runs `RandomSearch` on a two-dimensional noisy quadratic and then validates the recommendation with 100 fresh replications. After adding `examples/noisyQuadratic` to the path as shown above:

```matlab
workflow = run_noisy_quadratic_random_search_validation();

workflow.optimisation.solverResult.toTable()   % search summary
workflow.validationResult.toTable()            % validation summary
```

The [Getting Started guide](docs/GETTING_STARTED.md) goes through this example step by step. It then shows how to connect your own simulation model, add constraints, choose a solver and write a new one. The [Getting Started example](examples/gettingStarted/README.md) is a standalone, executable version of the workflow for a user-defined simulation model.

## Examples

| Folder | Content |
| --- | --- |
| [`examples/gettingStarted`](examples/gettingStarted/README.md) | Standalone executable tutorial: a user-defined stochastic simulator, finite-budget random search and separate post-optimisation validation |
| [`examples/noisyQuadratic`](examples/noisyQuadratic) | Small optimisation and validation workflows for each solver, and a four-solver conformance check |
| [`examples/inventorySS`](examples/inventorySS/README.md) | Periodic-review (s,S) inventory problem with integer decisions and a stochastic service constraint; RandomSearch–ABS benchmark; fixed-policy comparison with published values |
| [`examples/bbobNoisy`](examples/bbobNoisy/README.md) | Noisy BBOB test functions, four solver workflows, and the finite-budget Tier-C study protocol with separate validation and reporting |

The inventory and BBOB folders contain the code of the computational studies reported in the associated article:
- Inventory study: separate validation reclassified 2 of 40 recommendations that had been estimated feasible during optimisation.
- BBOB study: 2,880 optimisation runs were assessed with 4,320 validation records.

The study records are kept in versioned evidence packages outside this repository. Running an example generates new stochastic evaluations; it does not reproduce the retained records. See [Reproducibility](docs/REPRODUCIBILITY.md).

## Verification

Run the complete unit and integration suite from the root of a Git clone:

```matlab
addpath(fullfile(pwd, 'scripts'));
results = runAllTests();
```

`runAllTests` runs every test under `tests`, including the tests that execute complete optimisation, benchmark and publication workflows.

Recorded test results:

| Revision | Result |
| --- | --- |
| `457b1d2` (public) | Full suite under MATLAB R2026a Update 4: 740 passed, 0 failed, 0 incomplete |
| Development tree with the corrections released in `5f920e5` | Unit collection 541/541 passed; applicable integration subset 248/248 passed (same MATLAB release); the 193 scientific-workflow tests were excluded from this run by design |
| `5f920e5` (public) | Contains those verified corrections; no separate full-suite run of this revision is recorded |

The tests cover:
- oracle evaluation, estimation and feasibility assessment;
- archive admission, pooling and rejection of incompatible or overlapping evidence;
- budget accounting and random-number construction and replay;
- solver workflows on continuous and integer problems;
- the separation of validation from optimisation.

These are historical records for the listed revisions; the test suite was not rerun for release 1.0.0. The released installer `SBSO-1.0.0.mltbx` was checked separately with an installation verification under MATLAB R2026a Update 4 on Windows 64-bit, which passed: the toolbox installed with the expected version and identifier, the SBSO classes resolved from the installed package, and the noisy-quadratic quick start completed its 50 optimisation and 100 validation replications.

## Citation

If you use SBSO in your research, please cite the version you used. For SBSO 1.0.1:

> Pouryousefzadeh, E. (2026). SBSO: A MATLAB Research-Software Framework for Stochastic Black-Box Simulation Optimisation (Version 1.0.1) [Computer software]. Zenodo. https://doi.org/10.5281/zenodo.25401558

For SBSO 1.0.0:

> Pouryousefzadeh, E. (2026). SBSO: A MATLAB Research-Software Framework for Stochastic Black-Box Simulation Optimisation (Version 1.0.0) [Computer software]. Zenodo. https://doi.org/10.5281/zenodo.25389200

The version DOIs [10.5281/zenodo.25401558](https://doi.org/10.5281/zenodo.25401558) and [10.5281/zenodo.25389200](https://doi.org/10.5281/zenodo.25389200) identify releases 1.0.1 and 1.0.0 exactly. The concept DOI [10.5281/zenodo.25389199](https://doi.org/10.5281/zenodo.25389199) refers to SBSO as a whole and always resolves to the latest version. Citation metadata for the current version is in [`CITATION.cff`](CITATION.cff), from which GitHub's "Cite this repository" button produces APA and BibTeX entries. An article describing SBSO has been prepared for submission; its reference will be added here once it is available.

## Licence

SBSO is distributed under the [BSD 3-Clause License](LICENSE).
