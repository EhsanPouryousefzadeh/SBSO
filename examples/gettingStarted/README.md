# Getting Started: User-Defined Stochastic Simulation Optimisation

## Purpose

This example demonstrates the formulation and solution of a finite-budget
stochastic simulation optimisation problem using a user-defined simulation
model. It covers simulator integration, Monte Carlo estimation, random
search, replication-budget management and separate post-optimisation
validation of the recommended decision.

The example provides a standalone implementation of the workflow described
in [Section 9 of the Getting Started guide](../../docs/GETTING_STARTED.md#9-connect-your-own-simulation-model).

## Problem formulation

The illustrative stochastic simulation model returns, at each replication,
the objective observation

$$
Y(x,Z) = 10 + (x_1-1)^2 + 1.5(x_2-2)^2 + 0.2Z,
\qquad Z \sim \mathcal{N}(0,1).
$$

The optimisation problem is

$$
\min_{x \in [0,4]^2} f(x),
\qquad f(x) = \mathbb{E}_Z[Y(x,Z)],
$$

with analytical reference solution

$$
x^\star = (1,2), \qquad f(x^\star) = 10.
$$

The solver has access only to simulated observations of $Y(x,Z)$, not to
$f$. Finite-budget random search evaluates 8 candidates with 4 replications
each (a search budget of 32 replications), and the recommended decision is
then re-estimated with 40 validation replications under a separate
simulation RNG configuration. The analytical solution serves as a reference
for interpretation; the search is not guaranteed to attain it.

## Files

| File | Role |
| --- | --- |
| `myStochasticCostSimulator.m` | Replication-level simulator: returns one objective observation at a decision, using the random stream supplied by SBSO. |
| `myFirstSBSOExperiment.m` | Formulates the problem, runs the random search, performs the post-optimisation assessment and displays the result tables. |

## Requirements

- MATLAB R2026a or later.
- SBSO v1.0.0 or later, either as the installed MATLAB toolbox or as a
  GitHub source distribution.

No additional MathWorks products are required for this example.

## Running the example

How to obtain the tutorial depends on how SBSO was installed.

**Installed SBSO v1.0.1 toolbox.** The tutorial is included in the toolbox
package, in the `examples/gettingStarted` folder of the SBSO installation
folder. The toolbox installation places SBSO on the MATLAB path; no setup
script is needed. To locate the folder:

```matlab
sbsoRoot = fileparts(fileparts(fileparts(fileparts(which('sbso.core.Problem')))));
tutorialFolder = fullfile(sbsoRoot, 'examples', 'gettingStarted')
```

**Installed SBSO v1.0.0 toolbox.** Obtain the `examples/gettingStarted`
folder from the public
[GitHub repository](https://github.com/EhsanPouryousefzadeh/SBSO). The
toolbox installation already places SBSO on the MATLAB path; no setup script
is needed.

**GitHub source distribution.** With the repository root as the Current
Folder, add SBSO to the path:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
```

In all cases, copy `gettingStarted` to a working folder of your own, make
that folder the Current Folder and run:

```matlab
myFirstSBSOExperiment
```

## Interpreting the results

The optimisation result records the search-time objective estimates,
evaluated candidates and provisional incumbent. The validation result
reports a separate estimate of the recommended decision's expected
objective and its statistical uncertainty.

| Table | Content |
| --- | --- |
| `optimisationResult.toTable()` | Search summary: termination status, candidate evaluations and replications used. |
| `optimisationResult.incumbentTable()` | Search incumbent and its search-time estimate. |
| `optimisationResult.archiveTable()` | Search-time estimates for all evaluated candidates. |
| `validationResult.toTable()` | Validation summary: status, replications used and the validation estimate with its confidence interval half-width. |
| `validationResult.candidateTable()` | Validation estimate for the assessed candidate. |

The two results serve different purposes and should be interpreted
accordingly. Search-time estimates drive candidate selection and may be
affected by selection bias; the validation estimate is based on separate
replications. The analytical minimiser provides a reference for
interpretation, not a required outcome of the finite-budget search.

## Adapting the example

- Preserve the interface `output = myStochasticCostSimulator(x, context)`
  and replace the replication-level model with your own simulation logic.
- Generate random numbers from `context.Stream` wherever your model allows
  it.
- Adapt the decision space, objective mapping, problem name, `ProblemId`
  and model metadata.
- Keep the model definition consistent between the optimisation and
  validation problems, and configure validation randomness separately.
- Choose a solver and replication budgets appropriate for the problem.
- Check solver compatibility before introducing integer decision variables
  (`IntegerBoxSpace`) or stochastic constraints.

More advanced configurations are described in the
[Getting Started guide](../../docs/GETTING_STARTED.md).
