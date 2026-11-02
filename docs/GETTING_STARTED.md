# Getting Started with SBSO

*A practical step-by-step guide for MATLAB users*

This guide is for people who know basic MATLAB but are new to **SBSO (Stochastic Black-Box Simulation Optimisation)**. You do not need to understand the internal toolbox classes before running your first example.

**Your learning path:** set up SBSO → run a small optimisation → inspect the recommendation → validate it with separate simulation evidence → connect your own simulation.

## Contents

**Part I — Your first successful run**

1. [Welcome: what SBSO does](#1-welcome-what-sbso-does)
2. [Before you begin](#2-before-you-begin)
3. [Set up SBSO in MATLAB](#3-set-up-sbso-in-matlab)
4. [Run your first optimisation and validation](#4-run-your-first-optimisation-and-validation)
5. [Understand the results](#5-understand-the-results)

**Part II — The essential controls**

6. [Change the optimisation settings](#6-change-the-optimisation-settings)
7. [Choose a solver](#7-choose-a-solver)
8. [Explore the other examples](#8-explore-the-other-examples)

**Part III — Use SBSO with your own simulation**

9. [Connect your own simulation model](#9-connect-your-own-simulation-model)
10. [Save and interpret your results](#10-save-and-interpret-your-results)
11. [Troubleshooting](#11-troubleshooting)
12. [Where to go next](#12-where-to-go-next)

---

## Part I — Your first successful run

### 1. Welcome: what SBSO does

Suppose you have a simulator that calculates the operating cost of a system. You can change a few inputs, but each run gives a slightly different cost because demand, arrivals, processing times, or other factors are random.

SBSO helps you **search for useful input decisions when simulator outputs are noisy and simulation effort is limited**.

| Term | Plain-language meaning |
| --- | --- |
| **Candidate** | One decision to try, such as two inventory parameters or two operating settings. |
| **Simulation replication** | One stochastic simulation run at that candidate. Repeating it produces more evidence. |
| **Objective estimate** | A Monte Carlo summary of the observed simulation outcomes. |
| **Optimisation budget** | The amount of simulation effort allowed during the search. |
| **Provisional recommendation** | A decision proposed by the solver using the evidence collected during optimisation. |
| **Post-optimisation validation** | A separate stochastic assessment of a selected decision, after the search is complete. |

A typical SBSO experiment follows this sequence:

```text
Define a problem and its simulation
    -> choose a supported solver and effort budget
    -> evaluate candidate decisions during optimisation
    -> obtain a provisional recommendation
    -> evaluate the selected decision in a separate validation stage
    -> inspect and report the evidence
```

Here, **post-optimisation validation** means reassessing a selected decision using additional simulation evidence. It does **not** mean verifying or validating whether the simulation model accurately represents a real system.

SBSO **does not guarantee** that the recommendation is globally optimal or exactly feasible. The evidence is based on finite stochastic samples. You will see both optimisation and separate validation in your first example.

### 2. Before you begin

You will need:

- MATLAB and basic familiarity with the Command Window and MATLAB Editor.
- The SBSO repository, downloaded or cloned from [GitHub](https://github.com/EhsanPouryousefzadeh/SBSO).
- Permission to run local MATLAB scripts.

**Tested environment:** These tutorial workflows were exercised with MATLAB **R2026a Update 4** at SBSO revision `bbff5510fad9f033e22c05a99c8ba8b6f5fafe8d`. This identifies a tested configuration, not the minimum supported MATLAB version or a guarantee of identical stochastic outputs on other systems.

The first `RandomSearch` example does **not** use MathWorks `bayesopt`. `GaussianProcessBO` requires **Statistics and Machine Learning Toolbox**; the *parallel* BBOB Tier-C runners additionally require **Parallel Computing Toolbox**. Not every toolbox is needed for every lesson. For finite-sample uncertainty intervals, `MeanEstimator` calculates Student-t quantiles using `betaincinv`; it does not switch between `tinv` and a normal-quantile approximation based on installed toolboxes. Check `betaincinv` availability when establishing compatibility with a particular MATLAB release.

For the lessons below, **the repository root** means the folder containing `src`, `scripts`, `examples`, and `README.md`.

### 3. Set up SBSO in MATLAB

**What you will do:** make SBSO's MATLAB package available in the current MATLAB session.

1. Open MATLAB.
2. Set **Current Folder** to your SBSO repository root.
3. Paste these commands into the Command Window:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
```

You should see a message saying that SBSO's `src` folder was added to the MATLAB path.

Check which copy MATLAB will use:

```matlab
which -all sbso.core.Problem
which -all sbso.core.EvaluationOracle
which -all runAllTests
```

The first resolved SBSO classes should come from **your intended repository's `src` folder**. If MATLAB also lists another SBSO checkout, check path precedence before continuing. Do not add the entire repository recursively with `addpath(genpath(...))`.

**Next:** keep MATLAB in the repository root for the built-in example.

### 4. Run your first optimisation and validation

**What you will do:** optimise a small two-decision noisy quadratic and then assess the recommendation using separate simulation replications.

In MATLAB, with Current Folder still set to the repository root:

```matlab
addpath(fullfile(pwd, 'examples', 'noisyQuadratic'));

workflow = run_noisy_quadratic_random_search_validation();
```

This existing SBSO example uses `RandomSearch`. Under its default settings, it requests:

| Work | Default configuration | Simulation replications if completed |
| --- | --- | ---: |
| Optimisation | 10 candidates × 5 replications each | 50 |
| Separate validation | 1 provisional recommendation × 100 replications | 100 |
| **Both stages** | | **150** |

**What happened?** `RandomSearch` sampled candidate decisions and obtained stochastic evaluations through `EvaluationOracle`. The solver returned a provisional recommendation. `ValidationProtocol` then evaluated that recommendation with its own validation allowance. Validation did **not** continue the finished search or update its archive.

The variable `workflow` contains the search result and the separate validation result. **Running this command performs new stochastic evaluations**; it does not reproduce separately retained empirical study results.

> **If you see a different objective value from another demonstration:** this is a stochastic example. Compare configurations and recorded provenance before interpreting differences. Do not treat any single result as a numerical acceptance target.

### 5. Understand the results

**What you will do:** inspect what SBSO searched, what it recommended, and what its separate validation found.

Run the following commands, one group at a time:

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

In the solver summary, look for fields such as `TerminationStatus`, `NumCandidateEvaluations`, `NumReplications`, and `IncumbentObjectiveEstimate`. These describe **optimisation-time** work and estimates.

Now inspect the separate assessment:

```matlab
% Validation-level summary
workflow.validationResult.toTable()

% Per-candidate validation details
workflow.validationResult.candidateTable()
```

Look for `Status`, `TotalValidationReplications`, `SelectedObjectiveEstimate`, and `SelectedObjectiveHalfWidth` in the validation summary. The validation mean and optimisation-time incumbent estimate need not be identical: they come from different finite samples. For the completed default example, confirm **50** in the optimisation summary's `NumReplications` and **100** in the validation summary's `TotalValidationReplications`; also inspect `TerminationStatus` and validation `Status`. Report actual counts if a run ends early.

**How to recognise a completed first run:** With the default settings, a normally completed run has 10 candidate evaluations, 50 optimisation replications, and 100 validation replications. Check status fields as well as the counts:

| Result field | What it tells you |
| --- | --- |
| `TerminationStatus` | Why the **optimisation** stopped. In a normally completed configured search, inspect the accompanying `TerminationReason`; do not assume every termination indicates success. |
| `NumCandidateEvaluations` / `NumReplications` | How many candidate evaluations and individual stochastic replications the **search** actually performed. |
| `IncumbentObjectiveEstimate` | The provisional recommendation's **optimisation-time** objective estimate, not its final validated performance. |
| Validation `Status` / `TotalValidationReplications` | Whether the **separate assessment** completed, and how many validation replications were actually used. |
| `SelectedObjectiveEstimate` / `SelectedObjectiveHalfWidth` | Validation-time estimate and reported uncertainty half-width for the selected candidate. These are finite-sample summaries, not exact performance certificates. |

For deeper inspection, the individual retained validation evaluation result is available through:

```matlab
validationEvidence = workflow.validationResult.evaluationResult(1);
validationEvidence.toTable()
```

The first example evaluates one recommendation, so candidate index `1` is appropriate. A reported uncertainty half-width is an estimator-based summary under its assumptions, **not** proof of independent sampling, exact feasibility, or a certified bound on an unknown expected objective.

**You have now completed the full first SBSO lifecycle:** optimise → recommend → validate → inspect.

---

## Part II — The essential controls

### 6. Change the optimisation settings

**What you will do:** control how much stochastic evaluation effort is spent in each stage.

Try a smaller configuration using the **name-value parameters actually accepted by this example**:

```matlab
smallRun = run_noisy_quadratic_random_search_validation( ...
    'NumCandidates', 6, ...
    'NumReplicationsPerCandidate', 4, ...
    'NumValidationReplications', 30);

smallRun.optimisation.solverResult.toTable()
smallRun.validationResult.toTable()
```

If completed, the example uses **6 × 4 = 24 optimisation replications**, followed by **30 validation replications**. A *candidate evaluation* is not the same as a *replication*: an evaluation may consist of several simulation replications.

The example also accepts separate RNG settings:

```matlab
seededRun = run_noisy_quadratic_random_search_validation( ...
    'CandidateSeed', 5489, ...
    'OptimisationGlobalSeed', 12345, ...
    'ValidationGlobalSeed', 67890);
```

- `CandidateSeed` controls the solver's sampling of decision candidates.
- `OptimisationGlobalSeed` contributes to the optimisation simulation RNG schedule.
- `ValidationGlobalSeed` contributes to a separately configured validation RNG schedule.

**Recorded distinct seeds alone do not establish statistical independence**, and replay may depend on the simulator and MATLAB execution environment. See [Reproducibility](REPRODUCIBILITY.md).

#### Optional: assess a shortlist rather than one incumbent

This existing wrapper can also select an optimisation-time archive shortlist and validate each member:

```matlab
shortlistRun = run_noisy_quadratic_random_search_validation( ...
    'CandidateSource', 'archive-top-k', ...
    'ShortlistSize', 2, ...
    'NumValidationReplications', 20, ...
    'MaxValidationReplications', 40);

shortlistRun.validationResult.candidateTable()
```

This example requires at least two available archive candidates. Here the validation allowance is **2 × 20 = 40 replications**. The final selection can use validation evidence to choose between shortlisted candidates; therefore its reported estimate can be affected by **finite-sample selection effects**. The completed optimisation remains unchanged.

The wrapper does **not** accept arbitrary underlying solver options such as `MaxOptimisationReplications`. Use its documented name-value inputs or construct the solver directly as shown in Section 9.

### 7. Choose a solver

This public SBSO checkout provides **four implemented solver classes**, summarised below. They share evidence infrastructure, but **do not have identical capabilities**. Consult the [root README](../README.md) for the supported scope and restrictions of each solver.

| Solver | Decisions | Objective | Stochastic constraints | Beginner guidance |
| --- | --- | --- | --- | --- |
| `RandomSearch` | Continuous or integer boxes | Minimise or maximise | Supported | Start here; random candidate proposals. |
| `ArchiveBandSearch` (ABS) | Continuous or integer boxes | Minimise or maximise | Supported | An archive-guided, researcher-defined solver example. |
| `SPSA` | Continuous box | Minimise | Not supported | Stochastic approximation; final iterate may not have been directly evaluated during search. |
| `GaussianProcessBO` | Continuous box | Minimise | Not supported | Uses MathWorks `bayesopt`; requires Statistics and Machine Learning Toolbox. |

You can inspect small existing solver workflows in [`examples/noisyQuadratic`](../examples/noisyQuadratic). For example:

```matlab
absWorkflow = run_noisy_quadratic_archive_band_search_validation();
absWorkflow.validationResult.toTable()
```

To try SPSA or GPBO, use the corresponding `run_noisy_quadratic_spsa_validation` or `run_noisy_quadratic_gaussian_process_bo_validation` workflow in the same folder, after checking dependencies. These workflows are integration demonstrations, **not** evidence that one solver is generally better than another.

ABS uses heuristic archive-derived spatial quantities under Monte Carlo noise. Its bands are not certified Lipschitz bounds or confidence statements.

### 8. Explore the other examples

Once the noisy quadratic is familiar, the repository offers two application families:

- **[Inventory `(s,S)` example](../examples/inventorySS/README.md)** — bounded integer decisions, a stochastic service constraint, separate validation, and a published-reference numerical-consistency exercise. Start with the individual `run_inventory_ss_random_search.m` or `run_inventory_ss_archive_band_search.m` script, not the full benchmark.
- **[Noisy BBOB example](../examples/bbobNoisy/README.md)** — continuous stochastic problems with four small solver workflows, plus a larger Tier-C research-study protocol. Start with an individual `run_bbob_noisy_random_search.m` workflow, not the full Tier-C study.

Read each example's README before running it. The full inventory benchmark and BBOB Tier-C workflows are research experiments with substantial replication counts and specific evidence-provenance requirements. They are **not introductory exercises**, and their retained empirical study outputs are maintained separately from the public source checkout.

---

## Part III — Use SBSO with your own simulation

### 9. Connect your own simulation model

**What you will do:** create a simple stochastic operating-cost simulator, give SBSO two bounded decision variables, run `RandomSearch`, and assess the recommendation separately.

This lesson introduces the actual `FunctionSimulator`, `BoxSpace`, `MeanEstimator`, `RNGManager`, `Problem`, `RandomSearch`, and `ValidationProtocol` interfaces. It requires **no changes inside SBSO's `src` folder**.

#### The SBSO components you are connecting

The full script uses several classes, but **you do not need to implement these classes yourself**. The main changes for a real application are your simulator, valid decision bounds, response mapping, and experimental settings.

| Component | Role in the example | When adapting your model |
| --- | --- | --- |
| `myStochasticCostSimulator` | Performs **one stochastic replication** at a supplied decision. | **Replace its function body** with your simulation and use `context.Stream` for random draws. |
| `BoxSpace` | Defines which continuous decisions are allowed. | **Change the bounds** (and dimension); use a supported integer space when needed. |
| `FunctionSimulator` and `ObjectiveMap` | Connect the function to SBSO and extract its objective response. | Keep the adapter pattern; **update the function handle and output mapping**. |
| `MeanEstimator` | Summarises replicated observations and uncertainty. | Usually keep for the first experiment; choose and justify another estimator only if needed. |
| `RNGManager` | Supplies the stochastic replication contexts and streams. | Keep controlled streams; record and configure the intended seeds and RNG protocol. |
| `Problem` | Collects the static simulation problem definition. | Update its identity and model-specific components consistently for search and validation. |
| `RandomSearch` | Selects candidates within the optimisation allowance. | Start with it; adjust candidate count, replications and seed for your study. |
| `ValidationProtocol` | Separately assesses the returned recommendation. | Choose an explicit validation replication allowance; do not use it to resume search. |

#### Step A — Create your own working folder

Outside the SBSO repository, create a folder such as `SBSO_Tutorial`. In MATLAB Editor, create **two files** in that folder:

1. `myStochasticCostSimulator.m` — your one-replication simulation function.
2. `myFirstSBSOExperiment.m` — the experiment that runs optimisation and validation.

Run `setupPath` from Section 3 in the same MATLAB session. Then use MATLAB's **Current Folder** browser to switch to your `SBSO_Tutorial` folder. Both custom files must be in that current folder, or otherwise on the MATLAB path.

#### Step B — Write one simulation replication

Save the following complete MATLAB function as **`myStochasticCostSimulator.m`**:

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

The model's two decision values lie in `[0,4]`. A single call returns **one noisy scalar cost** in the `objective` field. The simulation does not try to optimise itself; it only evaluates a decision.

For this particular toy model, the **expected** cost is $\mathbb{E}[Y(x)] = 10 + (x_1-1)^2 + 1.5(x_2-2)^2$, with a minimum of **10** at $x=(1,2)$ within the decision box. Individual noisy observations can fall below 10, and finite-budget `RandomSearch` is not guaranteed to return $x=(1,2)$. This reference is for understanding the simulator, not for certifying solver convergence.

`context.Stream` comes from the SBSO RNG manager. Use this supplied stream for stochastic draws rather than calling the uncontrolled global `randn` inside your simulation. In your real model, this function would instead perform one actual simulation replication and return the response values your `ObjectiveMap` needs.

#### Step C — Configure, optimise, and validate

Save the following complete MATLAB script as **`myFirstSBSOExperiment.m`** in the same folder:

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

**Run this file:** With your `SBSO_Tutorial` folder selected as the MATLAB Current Folder, enter `myFirstSBSOExperiment` in the Command Window and press Enter.

**What you should observe:** if this illustrative experiment completes normally, the search accounts for **32 optimisation replications**, and validation uses **40 additional replications** to assess the provisional incumbent. The returned objective estimates are stochastic; this guide does not prescribe exact numerical values for them.

**How to interpret the custom experiment:** On normal completion, the expected effort counts are shown below. The objective estimates and recommended decision are stochastic outputs, not prescribed numerical answers.

| Stage | Expected completed-run accounting | Interpretation |
| --- | --- | --- |
| Optimisation | 8 candidate evaluations; 32 replications | Search-time evidence used to form a provisional recommendation. |
| Separate validation | 1 selected candidate; 40 replications | Additional evidence for the selected decision, without modifying the optimisation archive. |

The two objective estimates may differ because they use different finite samples. An observed estimate can even fall below the model's minimum **expected** cost of `10` without contradicting the mathematical model. Neither a narrow reported interval nor a single successful run establishes exact performance, exact feasibility, or convergence.

**Why are there two `Problem` objects?** They describe the *same* model and decision space but have separately configured RNG managers for the two evidence stages. A separate `Problem` object is a convenient tutorial choice, **not** a mandatory requirement of the validation API. Distinct seeds and separate objects do not, by themselves, prove statistical independence.

You can access `optimisationResult.NumReplications` and `validationResult.TotalValidationReplications` to check the accounted effort, or inspect the corresponding summary tables. Validation **does not alter** the original optimisation result, archive, trace, or budget.

#### Step D — What to change for your actual simulator

Replace the toy function body with one real simulation replication while preserving the two-argument `output = myStochasticCostSimulator(x, context)` interface. Then update:

- The `BoxSpace` bounds to match your valid continuous decisions (or use `IntegerBoxSpace` for supported integer workflows).
- The simulator output and `ObjectiveMap` to reflect your response of interest.
- The model name and `ProblemId`, and descriptive simulator metadata. Retain the actual simulator source and version separately; metadata alone is not a guarantee of model equivalence or archive-compatibility enforcement.
- Solver choice and finite simulation budgets to match your experiment.
- The validation configuration to give an explicit, separate assessment allowance.

For stochastic constraints, see the [inventory example](../examples/inventorySS/README.md) and the `ConstraintMap`/`FeasibilityAudit` source interfaces. Do not add a constraint to the `SPSA` or `GaussianProcessBO` examples: those public solver implementations do not support stochastic constraints.

### 10. Save and interpret your results

**What you will do:** export small summary tables outside the source repository.

The following example exports the **built-in** `workflow` created in Section 4. If you restarted MATLAB or cleared the workspace, rerun Section 4 first:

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

`tempdir` is used so the example does not add generated outputs to your Git repository. **Temporary files may be cleared**; choose a permanent folder outside the repository for real research records.

For your **custom simulator experiment** from Section 9, the analogous tables are `optimisationResult.toTable()` and `validationResult.toTable()`. Substitute those two expressions for the `workflow` assignments above when exporting the custom results; the two exercises do not create the same workspace variable names.

These CSV files are convenient **summaries**, not complete stochastic evidence. For research use, also retain your exact Git revision, MATLAB/toolbox environment, simulator version, problem and solver configuration, RNG and replication-context provenance, optimisation archive/trace, and separate validation records. See [Reproducibility](REPRODUCIBILITY.md) for evidence and replay boundaries.

Do not interpret a single observed estimate, a narrow interval, or a difference between two solver runs as proof of exact optimality, exact feasibility, or general algorithm superiority.

### 11. Troubleshooting

| Symptom | What to check |
| --- | --- |
| `Unrecognized function or variable 'setupPath'` | Start from the repository root and run `addpath(fullfile(pwd, 'scripts'))` first. |
| MATLAB cannot find `sbso.core.Problem` | Run `setupPath`; inspect `which -all sbso.core.Problem`. |
| MATLAB uses an older SBSO checkout | Inspect `which -all` and correct path order to select your intended checkout. |
| MATLAB cannot find `myStochasticCostSimulator` | Save the function under that exact filename; make your own tutorial folder the Current Folder or put it on the MATLAB path. |
| Error about `context.Stream` | Use `RNGManager(..., 'UseStreams', true)` and `randn(context.Stream)`; do not substitute an uncontrolled global RNG. |
| Invalid decision bounds | Check dimension, finite values, and strict lower/upper bounds for `BoxSpace`. |
| GPBO reports `bayesopt` unavailable | Install or enable Statistics and Machine Learning Toolbox, or use another supported solver. |
| The solver stops early or reports exhausted budget | Inspect `TerminationStatus`, replication allowance, and candidate-evaluation limits; do not silently raise experimental budgets. |
| Validation allowance is too small | Check `number of validated candidates × replications per candidate` against `MaxValidationReplications`. |
| Objective values differ between runs | Verify seeds, simulator version, RNG mode, configuration, environment, and retained stochastic evidence before drawing conclusions. |
| A constraint is estimated infeasible | Check the constraint definition and separate validation evidence; finite-sample estimates are not exact feasibility certificates. |

If your workflow still fails, inspect the original exception and the specific MATLAB entry-point file before changing the toolbox implementation. Do not suppress RNG collision or archive compatibility errors simply to make a run complete.

### 12. Where to go next

- **[SBSO root README](../README.md):** framework overview, four implemented public solvers and their supported scope, and quick start.
- **[Reproducibility guide](REPRODUCIBILITY.md):** RNG protocols, archive compatibility, validation boundaries, and scientific evidence retention.
- **[Inventory README](../examples/inventorySS/README.md)** and **[mathematical specification](../examples/inventorySS/PROBLEM_SPECIFICATION.md):** an integer constrained example.
- **[BBOB-Noisy README](../examples/bbobNoisy/README.md):** four continuous solver examples and the larger Tier-C research workflow.
- **[Tests and verification entry point](../scripts/runAllTests.m):** software checks; passing tests does not reproduce the manuscript's empirical studies.
- **[Citation information](../CITATION.cff)** and **[licence](../LICENSE)** for academic and software use.

**Remember the central SBSO distinction:** optimisation produces a *provisional recommendation from finite search evidence*; separate post-optimisation validation produces *additional finite-sample assessment evidence*, not a certificate of truth or a continuation of the completed search.
