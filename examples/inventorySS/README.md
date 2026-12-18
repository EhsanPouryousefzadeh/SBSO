# Periodic-Review (s,S) Inventory Example

## Purpose

`inventorySS` is a literature-grounded constrained stochastic inventory
application used to exercise SBSO's finite-budget evidence lifecycle. It
includes single-run optimisation workflows, a controlled solver benchmark,
a fixed-policy comparison with published reference values, and deterministic
reporting from previously generated evidence.

## Mathematical specification

The complete model, event chronology, cost definition, service response, and
finite-horizon conventions are defined in
[PROBLEM_SPECIFICATION.md](PROBLEM_SPECIFICATION.md).

The policy is represented as $(s,Q)$, with $S=s+Q$, and both decision
variables are integer-valued. The stochastic objective is expected total cost
per period. The constraint limits the expected demand-weighted unmet-demand
fraction, equivalently imposing a fill-rate-related requirement. Each Monte
Carlo replication is one finite inventory trajectory. Optimisation and
post-optimisation validation use separate evidence where the workflow includes
validation.

## Implemented workflows

The example provides workflows with distinct scientific purposes:

1. [RandomSearch](run_inventory_ss_random_search.m) performs one constrained
   optimisation run.
2. [ArchiveBandSearch](run_inventory_ss_archive_band_search.m) performs one
   constrained archive-band search run.
3. The [controlled RS--ABS benchmark](run_inventory_ss_full_benchmark.m)
   executes index-matched RS–ABS macroreplication runs with separate
   post-optimisation validation for descriptive aggregate comparison.
   These runs do not use a cross-solver common-random-number design.
4. The
   [published-reference consistency study](run_inventory_ss_published_reference_check.m)
   evaluates three fixed literature policies without running an SBSO solver.
5. The
   [publication-reporting generator](generateInventorySSPublishedReferenceReporting.m)
   transforms an existing evidence bundle into deterministic tables and
   figures without stochastic execution.

## RS--ABS benchmark interpretation

The controlled benchmark demonstrates the complete SBSO lifecycle:

```text
optimisation
  -> provisional recommendation
  -> separate validation
  -> aggregate reporting
```

The study reported in the associated article contains 20 macroreplications
for each of `RandomSearch` and `ArchiveBandSearch`, executed with development
revision `1a0de46` of the code released here. Each solver run uses 250
optimisation replications (10,000 in total), and each recommendation receives
200 fresh validation replications (8,000 in total).

All 40 recommendations were estimated feasible during optimisation. Fresh
validation classified 38 as feasible and reclassified 2, both close to the
service limit. Optimisation-time estimates determine the recommendation;
validation-time estimates are the reported assessment.

The runs do not share random numbers across solvers, so validated costs are
compared between solvers as unpaired samples (20 recommendations per solver,
or the 19 validation-feasible recommendations of each). The benchmark export
also tabulates index-matched RS--ABS differences for the 18 index pairs in
which both recommendations are validation-feasible. Equal run indices are
identifiers only, so these differences are descriptive and do not support
paired inference.

## Published-reference consistency study

The published reference is:

> Kleijnen, J.P.C., van Beers, W.C.M., and van Nieuwenhuyse, I. (2010),
> "Constrained optimization in expensive simulation: Novel approach",
> *European Journal of Operational Research*, 202, 164--174.
> DOI: [10.1016/j.ejor.2009.05.002](https://doi.org/10.1016/j.ejor.2009.05.002).

The comparison uses the three distinct DOE-Kri-MP policies reported for the
fixed-$m=10$ inventory experiment across the ten published
macro-replications:

- R1: $(s,Q)=(1043,70)$
- R2: $(s,Q)=(1057,41)$
- R3: $(s,Q)=(1046,59)$

The policies are fixed before SBSO evaluation, and the study performs no SBSO
optimisation. Each policy is evaluated using 10 Monte Carlo replications of
30,000 periods under the frozen RNG protocol. For all three policies, the
published total-cost and stockout values fall within the corresponding SBSO
95% Monte Carlo intervals. The SBSO response is the demand-weighted
unmet-demand fraction; the cited study calls its published demand-based
service measure a "stockout rate". The comparison retains these source-specific
terms rather than asserting identical simulator implementations.

This is descriptive external numerical consistency only. It is not:

- reproduction of DOE-Kri-MP;
- exact Arena reproduction;
- exact implementation identity;
- a statistical equivalence test;
- proof of simulator correctness;
- evidence of solver superiority; or
- proof that the published policies are true optima.

## Run a single optimisation example

From the repository root, run the following in MATLAB:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
addpath(fullfile(pwd, 'examples', 'inventorySS'));
outputs = run_inventory_ss_random_search();
```

This runs one optimisation workflow and returns provisional search evidence;
it does not perform separate validation or reproduce the frozen benchmark.
The complete benchmark and fixed-policy reference runners execute new
stochastic work and require a clean Git worktree. They should not be run
while documentation changes are uncommitted.

## Publication reporting

`generateInventorySSPublishedReferenceReporting.m` consumes an existing,
frozen MAT evidence bundle and creates exactly these publication artifacts:

- `PublishedReferencePublicationTable.csv`
- `PublishedReferencePublicationTable.tex`
- `published_reference_consistency.png`
- `published_reference_consistency.pdf`

The helper validates the stored study identity and evidence structure, then
derives the table and figure from the retained comparison evidence. It performs
no simulation, optimisation, validation, RNG preflight, or other stochastic
execution.

## Reproducibility boundary

Versioned empirical evidence and derived publication artifacts are maintained
separately from each other and from the source repository. Reporting treats the
primary empirical evidence as a read-only input and must not modify or replace
it. The retained packages are identified as `SBSO-inventorySS-benchmark-v1`
and `SBSO-inventorySS-published-reference-v1`; these evidence packages are
separate from the Git source checkout. Generated publication artifacts remain
derived reporting assets rather than primary stochastic evidence. This
repository does not provide access to the evidence packages.
