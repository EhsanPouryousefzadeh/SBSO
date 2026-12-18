# Getting Started with SBSO

This guide is for MATLAB users who are new to SBSO. It starts with a complete optimisation and validation run on a built-in example, then shows how to connect your own simulation model, add stochastic constraints, choose a solver and integrate a new one.

## Contents

**Part I: First run**

1. [What SBSO does](#1-what-sbso-does)
2. [Before you begin](#2-before-you-begin)
3. [Set up SBSO in MATLAB](#3-set-up-sbso-in-matlab)
4. [Run your first optimisation and validation](#4-run-your-first-optimisation-and-validation)
5. [Understand the results](#5-understand-the-results)

**Part II: Essential controls**

6. [Change the optimisation settings](#6-change-the-optimisation-settings)
7. [Choose a solver](#7-choose-a-solver)
8. [Explore the other examples](#8-explore-the-other-examples)

**Part III: Your own models and solvers**

9. [Connect your own simulation model](#9-connect-your-own-simulation-model)
10. [Add stochastic constraints](#10-add-stochastic-constraints)
11. [Save and interpret your results](#11-save-and-interpret-your-results)
12. [Integrate your own solver](#12-integrate-your-own-solver)
13. [Troubleshooting](#13-troubleshooting)
14. [Where to go next](#14-where-to-go-next)

---

## Part I: First run

### 1. What SBSO does

Suppose you have a simulator that returns the operating cost of a system. You can change a few inputs, but each run gives a slightly different cost because demand, arrivals or processing times are random. SBSO searches for good input decisions when every evaluation is a noisy Monte Carlo estimate and the number of simulation runs is limited.

| Term | Meaning |
| --- | --- |
| Candidate | One decision to evaluate, such as two inventory parameters. |
| Replication | One stochastic simulation run at a candidate. |
| Objective estimate | The sample mean of the replications, with a confidence half-width. |
| Optimisation budget | The number of replications the search may use. |
| Recommendation | The decision the solver returns, chosen from evidence collected during the search. |
| Post-optimisation validation | A fresh set of replications at the recommendation, run after the search has finished. |

A typical SBSO experiment follows this sequence:

```text
Define the problem and its simulator
    -> choose a solver and an optimisation budget
    -> evaluate candidates during the search
    -> obtain a recommendation
    -> validate the recommendation with fresh replications
    -> report both stages
```

Post-optimisation validation reassesses a selected decision with new simulation output. It is not validation of the simulation model against a real system. Because all estimates come from finite samples, the recommendation is a well-supported decision under the budget, not a certified optimum.

### 2. Before you begin

You need:
- MATLAB R2026a or later, with basic familiarity with the Command Window and the Editor.
- SBSO 1.0.1, installed either as the MATLAB toolbox `SBSO-1.0.1.mltbx` or as a Git clone of the [repository](https://github.com/EhsanPouryousefzadeh/SBSO) (see Section 3).

The tutorial workflows are documented as executed under MATLAB R2026a Update 4 at revision `bbff551`. For revision `5f920e5`, the options and methods used in this guide were checked by static inspection of the source; the tutorial was not rerun at that revision. SBSO requires MATLAB R2026a or later. The recorded verification was performed on Windows; Linux, macOS and MATLAB Online have not been verified for this release. `MeanEstimator` computes Student-t quantiles with the core MATLAB function `betaincinv`, so no toolbox is needed for confidence half-widths.

The core toolbox needs no other MathWorks product. Optional toolboxes are needed only for specific workflows:
- `GaussianProcessBO` requires the Statistics and Machine Learning Toolbox.
- The parallel BBOB Tier-C runners require the Parallel Computing Toolbox.

In this guide, the SBSO folder is the folder that contains `src`, `examples` and `README.md`: the toolbox installation folder, or the root of a Git clone.

### 3. Set up SBSO in MATLAB

#### Option A: MATLAB toolbox

Open `SBSO-1.0.1.mltbx` in MATLAB, or run `matlab.addons.install('SBSO-1.0.1.mltbx')`. Installation adds the SBSO `src` folder to the MATLAB path; there is no setup script to run. Check the installation with:

```matlab
which -all sbso.core.Problem
```

The result should be inside the MATLAB Add-Ons folder. The toolbox does not include the test suite or the `scripts` folder; use a Git clone for those (Option B).

#### Option B: Git clone

1. Open MATLAB.
2. Set the Current Folder to the repository root.
3. Run:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
```

MATLAB prints a message saying that the SBSO `src` folder was added to the path. To check which copy MATLAB will use:

```matlab
which -all sbso.core.Problem
which -all sbso.core.EvaluationOracle
which -all runAllTests
```

The first result should be in the `src` folder of the repository you intend to use. If another SBSO copy is listed, such as an installed toolbox, fix the path order before continuing. Do not add the whole repository with `addpath(genpath(...))`.

#### Locate the SBSO folder

With either option, this finds the SBSO folder, which the following sections use to reach the examples:

```matlab
sbsoRoot = fileparts(fileparts(fileparts(fileparts(which('sbso.core.Problem')))));
```

### 4. Run your first optimisation and validation

This step optimises a two-dimensional noisy quadratic with `RandomSearch` and then validates the recommendation with fresh replications. From a Git clone, with the Current Folder still set to the repository root:

```matlab
addpath(fullfile(pwd, 'examples', 'noisyQuadratic'));

workflow = run_noisy_quadratic_random_search_validation();
```

With the toolbox installed, or from any Current Folder, add the example folder with `addpath(fullfile(sbsoRoot, 'examples', 'noisyQuadratic'))` (Section 3) and run the same `workflow = ...` line.

The default settings request:

| Stage | Default configuration | Replications if completed |
| --- | --- | ---: |
| Optimisation | 10 candidates × 5 replications each | 50 |
| Validation | 1 recommendation × 100 replications | 100 |
| Total | | 150 |

`RandomSearch` sampled candidates and obtained their estimates through `EvaluationOracle`, then returned a recommendation. `ValidationProtocol` evaluated that recommendation within its own allowance of 100 replications. Validation does not continue the finished search or change its archive. The variable `workflow` holds both results.

Each run performs new stochastic evaluations. Different seeds or MATLAB environments can give different numbers, so compare configurations and recorded provenance before comparing results.

### 5. Understand the results

Inspect the search:

```matlab
% Search-level summary
workflow.optimisation.solverResult.toTable()

% Provisional recommendation and evidence from the search
workflow.optimisation.solverResult.incumbentTable()

% Candidate-level accumulated optimisation evidence
workflow.optimisation.solverResult.archiveTable()

% Recorded search progression
workflow.optimisation.solverResult.traceTable()
```

In the solver summary, the main fields are:
- `TerminationStatus` and `TerminationReason`;
- `NumCandidateEvaluations` and `NumReplications`;
- `IncumbentObjectiveEstimate`, the recommendation's estimate from the search.

Inspect the validation:

```matlab
% Validation-level summary
workflow.validationResult.toTable()

% Per-candidate validation details
workflow.validationResult.candidateTable()
```

| Field | Meaning |
| --- | --- |
| `TerminationStatus` | Why the search stopped; read it together with `TerminationReason`. |
| `NumCandidateEvaluations` / `NumReplications` | Candidate evaluations and replications the search actually used (10 and 50 by default). |
| `IncumbentObjectiveEstimate` | The recommendation's estimate from search-time evidence. |
| Validation `Status` / `TotalValidationReplications` | Whether validation completed, and the replications it used (100 by default). |
| `SelectedObjectiveEstimate` / `SelectedObjectiveHalfWidth` | The validation estimate and its confidence half-width. |

The search estimate and the validation estimate usually differ because they come from different samples. The validation estimate is the one to report as the assessment of the recommendation. The full validation evidence for a candidate is available as an `EvaluationResult`:

```matlab
validationEvidence = workflow.validationResult.evaluationResult(1);
validationEvidence.toTable()
```

The first example validates one recommendation, so candidate index `1` is the right one.

You have now completed the SBSO lifecycle: optimise, recommend, validate and inspect.

---

## Part II: Essential controls

### 6. Change the optimisation settings

The example accepts name-value options that set the effort in each stage:

```matlab
smallRun = run_noisy_quadratic_random_search_validation( ...
    'NumCandidates', 6, ...
    'NumReplicationsPerCandidate', 4, ...
    'NumValidationReplications', 30);

smallRun.optimisation.solverResult.toTable()
smallRun.validationResult.toTable()
```

This run uses 6 × 4 = 24 optimisation replications and 30 validation replications. A candidate evaluation can consist of several replications, so the two counts differ.

Random numbers are controlled separately for candidate sampling, optimisation and validation:

```matlab
seededRun = run_noisy_quadratic_random_search_validation( ...
    'CandidateSeed', 5489, ...
    'OptimisationGlobalSeed', 12345, ...
    'ValidationGlobalSeed', 67890);
```

- `CandidateSeed` controls the solver's sampling of candidates.
- `OptimisationGlobalSeed` sets the random-number schedule of the optimisation simulations.
- `ValidationGlobalSeed` sets the random-number schedule of the validation simulations.

Different global seeds change the derived schedules, but they do not by themselves guarantee non-overlapping random numbers or statistical independence. When a study needs separate randomness for optimisation and validation, configure separate allocations and check them; see [Reproducibility](REPRODUCIBILITY.md) for the available preflight checks.

#### Validate a shortlist instead of one recommendation

The example can also take the best few archive records and validate each of them:

```matlab
shortlistRun = run_noisy_quadratic_random_search_validation( ...
    'CandidateSource', 'archive-top-k', ...
    'ShortlistSize', 2, ...
    'NumValidationReplications', 20, ...
    'MaxValidationReplications', 40);

shortlistRun.validationResult.candidateTable()
```

This needs at least two archive candidates. The validation allowance here is 2 × 20 = 40 replications. When validation estimates are used to choose among several candidates, the estimate of the chosen candidate is affected by that selection; an unbiased assessment of it needs further independent replications.

The example accepts only the options shown above. To set other solver options, such as `MaxOptimisationReplications`, construct the solver directly as in Section 9.

### 7. Choose a solver

The four solvers share the evaluation, archive, budget and validation infrastructure, but their scopes differ:

| Solver | Decisions | Objective | Stochastic constraints | Notes |
| --- | --- | --- | --- | --- |
| `RandomSearch` | Continuous or integer box | Minimise or maximise | Supported | Good starting point; random proposals. |
| `ArchiveBandSearch` (ABS) | Continuous or integer box | Minimise or maximise | Supported | Ranks candidates using the pooled archive records. |
| `SPSA` | Continuous box | Minimise | Not supported | Stochastic approximation; the returned final iterate need not have been evaluated itself. |
| `GaussianProcessBO` | Continuous box | Minimise | Not supported | Uses MathWorks `bayesopt`; requires the Statistics and Machine Learning Toolbox. |

Each solver has small workflows in [`examples/noisyQuadratic`](../examples/noisyQuadratic). For example:

```matlab
absWorkflow = run_noisy_quadratic_archive_band_search_validation();
absWorkflow.validationResult.toTable()
```

`run_noisy_quadratic_spsa_validation` and `run_noisy_quadratic_gaussian_process_bo_validation` work the same way. These workflows show how each solver is integrated; they are not performance comparisons.

### 8. Explore the other examples

- **[Inventory (s,S) example](../examples/inventorySS/README.md):** integer decisions, a stochastic service constraint and separate validation. Start with `run_inventory_ss_random_search.m` or `run_inventory_ss_archive_band_search.m`.
- **[Noisy BBOB example](../examples/bbobNoisy/README.md):** continuous noisy test functions with small workflows for all four solvers. Start with `run_bbob_noisy_random_search.m`.

Add a folder to the path with `addpath(fullfile(sbsoRoot, 'examples', 'inventorySS'))` or `'bbobNoisy'`. Both folders also contain the full study workflows of the associated article. These are large experiments with fixed protocols and provenance checks that record or check the Git state, so run them from a Git clone; the BBOB Tier-C entry points require Windows. Read the example README before running them.

---

## Part III: Your own models and solvers

### 9. Connect your own simulation model

This section builds a small stochastic cost simulator, defines two bounded decisions, runs `RandomSearch` and validates the recommendation. It uses `FunctionSimulator`, `BoxSpace`, `MeanEstimator`, `RNGManager`, `Problem`, `RandomSearch` and `ValidationProtocol`, and requires no change to the SBSO source. A standalone executable implementation of this workflow is available in [`examples/gettingStarted`](../examples/gettingStarted/README.md).

| Component | Role | What to change for your model |
| --- | --- | --- |
| `myStochasticCostSimulator` | Runs one replication at a decision | Replace the body with your simulation; draw random numbers from `context.Stream`. |
| `BoxSpace` | Defines the allowed continuous decisions | Set the bounds and dimension; use `IntegerBoxSpace` for integer decisions. |
| `FunctionSimulator`, `ObjectiveMap` | Connect the function to SBSO and extract the objective | Update the function handle and the output mapping. |
| `MeanEstimator` | Sample mean and confidence half-width | Usually keep. |
| `RNGManager` | Supplies the random-number stream of each replication | Set and record the seeds and the protocol identifier. |
| `Problem` | Collects the problem definition | Give it a name and identifier for your model. |
| `RandomSearch` | Proposes and evaluates candidates | Set the number of candidates, replications and seed. |
| `ValidationProtocol` | Validates the recommendation | Set an explicit validation allowance. |

#### Step A: Create a working folder

Outside the SBSO repository, create a folder such as `SBSO_Tutorial` containing two files:

1. `myStochasticCostSimulator.m`, the one-replication simulator;
2. `myFirstSBSOExperiment.m`, the experiment script.

Make sure SBSO is on the MATLAB path (Section 3: installed toolbox, or `setupPath` in a Git clone), then make `SBSO_Tutorial` the Current Folder. With a Git clone, run `setupPath` in the same MATLAB session; the check at the top of the script refers to it.

#### Step B: Write one simulation replication

Save this function as `myStochasticCostSimulator.m`:

```matlab
function output = myStochasticCostSimulator(x, context)
% One stochastic observation of a toy two-decision operating cost.

x = double(x(:).');
if numel(x) ~= 2 || any(~isfinite(x))
    error('Expected two finite decision values.');
end
if ~isa(context.Stream, 'RandStream')
    error('A replication RandStream is required.');
end

meanCost = 10 + (x(1) - 1)^2 + 1.5 * (x(2) - 2)^2;
noise = 0.20 * randn(context.Stream);

output = struct('objective', meanCost + noise);
end
```

Each call returns one noisy cost in the field `objective`. The expected cost is $\mathbb{E}[Y(x)] = 10 + (x_1-1)^2 + 1.5(x_2-2)^2$, with minimum 10 at $x=(1,2)$ inside the box $[0,4]^2$. Individual observations can fall below 10, and a short random search will not necessarily return $(1,2)$.

`context.Stream` is the replication's random-number stream, created by `RNGManager`. Draw all random numbers from it rather than from the global generator, so that each replication is controlled and recorded.

#### Step C: Configure, optimise and validate

Save this script as `myFirstSBSOExperiment.m` in the same folder:

```matlab
% Run from your SBSO_Tutorial folder after Section 3 setup.
assert(~isempty(which('sbso.core.Problem')), ...
    'SBSO is not on the MATLAB path. Run setupPath first.');

% 1. Decisions, simulator, estimator, and objective mapping.
space = sbso.space.BoxSpace([0 0], [4 4]);
simulator = sbso.simulation.FunctionSimulator( ...
    @myStochasticCostSimulator, ...
    'Name', 'myStochasticCostSimulator', ...
    'Metadata', struct('modelVersion', 'tutorial-v1'));
estimator = sbso.estimation.MeanEstimator('ConfidenceLevel', 0.95);
objectiveMap = @(output, x, context) output.objective;

% 2. Optimisation Problem and simulation RNG configuration.
optimisationRNG = sbso.rng.RNGManager(12345, ...
    'RNGProtocolId', 'tutorial-evaluation-v1', ...
    'SeedMode', 'evaluation', ...
    'UseStreams', true);

optimisationProblem = sbso.core.Problem( ...
    'Name', 'tutorialOperatingCost', ...
    'ProblemId', 'tutorialOperatingCost_v1', ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', objectiveMap, ...
    'Estimator', estimator, ...
    'RNGManager', optimisationRNG, ...
    'ObjectiveSense', 'minimize');

% 3. Search: 8 candidates, 4 replications each (32 in total).
solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 8, ...
    'NumReplicationsPerCandidate', 4, ...
    'CandidateSeed', 5489);
optimisationResult = solver.solve(optimisationProblem);

optimisationResult.toTable()
optimisationResult.incumbentTable()
optimisationResult.archiveTable()

% 4. Same model, separately configured validation RNG context.
validationRNG = sbso.rng.RNGManager(67890, ...
    'RNGProtocolId', 'tutorial-evaluation-v1', ...
    'SeedMode', 'evaluation', ...
    'UseStreams', true);

validationProblem = sbso.core.Problem( ...
    'Name', 'tutorialOperatingCost', ...
    'ProblemId', 'tutorialOperatingCost_v1', ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', objectiveMap, ...
    'Estimator', estimator, ...
    'RNGManager', validationRNG, ...
    'ObjectiveSense', 'minimize');

% 5. Validate the provisional incumbent using 40 new replications.
validationProtocol = sbso.validation.ValidationProtocol( ...
    'Name', 'tutorialPostOptimisationValidation', ...
    'ProtocolId', 'tutorialValidation_v1', ...
    'NumValidationReplications', 40, ...
    'MaxValidationReplications', 40, ...
    'CandidateSource', 'incumbent', ...
    'SelectionRule', 'min-objective', ...
    'AllowDiagnosticFallback', false);

validationResult = validationProtocol.validate( ...
    validationProblem, optimisationResult);

validationResult.toTable()
validationResult.candidateTable()
```

Run it by typing `myFirstSBSOExperiment` in the Command Window.

| Stage | Completed-run accounting | Role |
| --- | --- | --- |
| Optimisation | 8 candidate evaluations; 32 replications | Search-time evidence that determines the recommendation |
| Validation | 1 candidate; 40 replications | Fresh evidence that assesses the recommendation |

`optimisationResult.NumReplications` and `validationResult.TotalValidationReplications` give these counts. Validation does not modify the optimisation result, archive, trace or budget.

The script uses two `Problem` objects that describe the same model with different random-number managers for optimisation and validation. This gives validation its own random-number configuration; it does not by itself guarantee that the two schedules do not overlap, which a study should configure and check as described in [Reproducibility](REPRODUCIBILITY.md). `ValidationProtocol` itself accepts any `Problem` for the same model.

#### Step D: Adapt it to your simulator

Keep the interface `output = myStochasticCostSimulator(x, context)` and replace the body with one replication of your model. Then update:
- the `BoxSpace` bounds, or use `IntegerBoxSpace` for integer decisions;
- the simulator output and `ObjectiveMap`;
- the problem name, `ProblemId` and simulator metadata (for example a model version);
- the solver and the optimisation budget;
- the validation allowance.

### 10. Add stochastic constraints

`RandomSearch` and `ArchiveBandSearch` support stochastic constraints; `SPSA` and `GaussianProcessBO` do not. A constraint is written as a residual $g_j(x) \le 0$. A physical requirement $r_j(x) \le b_j$ becomes $g_j(x) = r_j(x) - b_j$. The residual is returned by a `ConstraintMap` with the same signature as `ObjectiveMap`. It may return a numeric scalar or vector, or a struct with one scalar field per constraint.

`sbso.constraints.FeasibilityAudit` decides feasibility from the estimated residuals:
- `'point-estimate'` (the default) accepts a decision when $\hat g_j \le \varepsilon_j$;
- `'uncertainty-aware'` accepts a decision when $\hat g_j + h_j \le \varepsilon_j$, where $h_j$ is the confidence half-width.

The tolerance $\varepsilon_j$ is set with `'Tolerance'` and defaults to 0.

The inventory example (`examples/inventorySS/makeInventorySSProblem.m`) uses this pattern with a service limit of 0.10:

```matlab
feasibilityAudit = sbso.constraints.FeasibilityAudit( ...
    'Rule', 'point-estimate', ...
    'Tolerance', 0, ...
    'ConstraintNames', "unmetDemandFractionLimit", ...
    'Name', 'inventorySSPointEstimateFeasibilityAudit');

% passed to sbso.core.Problem together with
%   'ConstraintMap', @localConstraintResponse, ...
%   'FeasibilityAudit', feasibilityAudit, ...

function value = localConstraintResponse(output, ~, ~)
value = struct( ...
    'unmetDemandFractionLimit', output.delta_N - 0.10);
end
```

With constraints, the default incumbent rule `'feasible-min-objective'` recommends the best estimated-feasible record. If no record is estimated feasible, `RandomSearch` and `ArchiveBandSearch` return the least-violating record as a diagnostic fallback and report this in `TerminationStatus` (`completed-no-feasible-incumbent` for `RandomSearch`, `no-feasible-incumbent` for `ArchiveBandSearch`) and `TerminationReason`. Always inspect the recommendation's feasibility classification and the termination information before reporting it. Validation re-estimates both the objective and the constraints, so a recommendation can be reclassified with fresh evidence. Report the validation classification together with the search-time one.

### 11. Save and interpret your results

This example exports the summaries of the built-in `workflow` from Section 4 to a folder outside the repository:

```matlab
outputFolder = fullfile(tempdir, 'SBSO_GettingStarted_Results');
if ~isfolder(outputFolder)
    mkdir(outputFolder);
end

optimisationSummary = workflow.optimisation.solverResult.toTable();
validationSummary = workflow.validationResult.toTable();

writetable(optimisationSummary, ...
    fullfile(outputFolder, 'optimisation_summary.csv'));
writetable(validationSummary, ...
    fullfile(outputFolder, 'validation_summary.csv'));

outputFolder
```

`tempdir` keeps generated files out of the Git repository, but temporary folders may be cleared; use a permanent folder for research records. For the custom experiment in Section 9, use `optimisationResult.toTable()` and `validationResult.toTable()` in place of the two `workflow` expressions.

The CSV files are summaries. For research use, also keep:
- the Git revision;
- the MATLAB and toolbox versions;
- the simulator version;
- the problem and solver configuration;
- the random-number configuration;
- the optimisation archive and trace (`archiveTable`, `batchesTable`, `traceTable`);
- the validation results.

[Reproducibility](REPRODUCIBILITY.md) describes what each record supports.

### 12. Integrate your own solver

A new solver is a subclass of `sbso.core.Solver` with one method to implement, `result = solve(obj, problem)`, which must return an `sbso.core.SolverResult`. The base class keeps the name, identifier, options and metadata, and provides protected helpers for the common infrastructure. Solvers never call the simulator directly. Every evaluation goes through the problem's `EvaluationOracle`, so random-number control, estimation, feasibility assessment, archive admission and provenance are the same for every solver.

`RandomSearch.solve` (`src/+sbso/+algorithms/RandomSearch.m`) is the reference implementation of this pattern:

```matlab
problem = obj.validateProblem(problem);
oracle  = problem.createEvaluationOracle();
archive = obj.createArchive(problem);
budget  = obj.createBudgetController( ...
    'MaxOptimisationReplications', maxReplications);
trace   = obj.emptyTraceTable();

while budget.canEvaluate(n)
    x = ...;                                   % your candidate rule
    evaluationResult = oracle.evaluate(x, n);  % n replications at x
    archive.update(evaluationResult);          % admission-controlled pooling
    budget.consume(n);
    % update your search state from archive.getRecord(x) or evaluationResult
end

incumbentRecord = archive.getIncumbent("feasible-min-objective");  % minimisation
result = obj.createSolverResult( ...
    'Problem', problem, 'Archive', archive, ...
    'IncumbentRecord', incumbentRecord, 'Budget', budget, ...
    'Trace', trace, 'TerminationStatus', "completed", ...
    'TerminationReason', "...", 'NumIterations', k, ...
    'RuntimeSeconds', runtimeSeconds, ...
    'Options', obj.Options, 'Metadata', obj.Metadata);
```

The outline leaves several responsibilities to your solver:
- **Trace and iteration accounting:** append a row with `traceRow` after each evaluation and pass the number of completed iterations as `NumIterations`.
- **Objective sense:** `archive.getIncumbent` minimises; for a maximisation problem, select the incumbent in the maximisation orientation, as `RandomSearch` does.
- **Empty archive:** `getIncumbent` raises an error when nothing was evaluated; return a result without an incumbent and a status such as `no-evaluations`.
- **No estimated-feasible record:** `'feasible-min-objective'` raises an error in that case; choose an explicit fallback, such as `'least-violating'`, and report it in `TerminationStatus` and `TerminationReason`.
- **Valid result:** `createSolverResult` validates its inputs; pass the problem, archive, budget, trace and status that belong to the same run.

This outline is taken from the `RandomSearch` source and is not a runnable file; `x`, `n`, `k`, `maxReplications` and `runtimeSeconds` stand for your own quantities. See `RandomSearch.m` for the complete version, including trace rows (`traceRow`), early termination, and incumbent selection for maximisation and for archives without an estimated-feasible record. `tests/unit/LocalConcreteSolver.m` is a minimal subclass that shows the constructor and the required return value.

A solver written this way can use any recommendation rule; record its meaning in `TerminationReason` and the metadata so that results are interpreted correctly. Its recommendations can be validated with `ValidationProtocol` like those of the built-in solvers. `ArchiveBandSearch` shows how a search can use the pooled archive records themselves as the input to its candidate selection.

### 13. Troubleshooting

| Symptom | What to check |
| --- | --- |
| `Unrecognized function or variable 'setupPath'` | `setupPath` belongs to a Git clone: start from the repository root and run `addpath(fullfile(pwd, 'scripts'))` first. An installed toolbox needs no setup script. |
| MATLAB cannot find `sbso.core.Problem` | Toolbox: check that SBSO is installed and enabled in the Add-On Manager. Git clone: run `setupPath`. Then inspect `which -all sbso.core.Problem`. |
| MATLAB uses another SBSO copy | Inspect `which -all`; disable the installed toolbox or correct the path order. |
| MATLAB cannot find `myStochasticCostSimulator` | Save the function under that exact file name in the Current Folder or on the path. |
| Error about `context.Stream` | Use `RNGManager(..., 'UseStreams', true)` and draw with `randn(context.Stream)`. |
| Invalid decision bounds | Check dimension, finite values and strict lower < upper bounds for `BoxSpace`. |
| `bayesopt` unavailable | Install the Statistics and Machine Learning Toolbox, or use another solver. |
| The solver stops early | Inspect `TerminationStatus`, `TerminationReason` and the budget settings. |
| Validation allowance too small | Check validated candidates × replications per candidate against `MaxValidationReplications`. |
| Results differ between runs | Compare seeds, simulator version, random-number mode, configuration and environment. |
| Archive compatibility or seed-collision error | The evidence being combined is not compatible, or a seed would be reused. Correct the configuration; do not suppress the check. |

### 14. Where to go next

- [README](../README.md): overview, solver scope and verification record.
- [Reproducibility](REPRODUCIBILITY.md): random-number protocols, archive admission, validation and the study evidence.
- [Inventory README](../examples/inventorySS/README.md) and [problem specification](../examples/inventorySS/PROBLEM_SPECIFICATION.md): a constrained integer application.
- [BBOB-Noisy README](../examples/bbobNoisy/README.md): continuous test problems and the Tier-C study workflow.
- [`scripts/runAllTests.m`](../scripts/runAllTests.m): the complete test suite, including the scientific-workflow tests (Git clone only).
- [Citation information](../CITATION.cff) and [licence](../LICENSE).
