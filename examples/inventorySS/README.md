# inventorySS example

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

The policy is represented as \((s,Q)\), with \(S=s+Q\), and both decision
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
   executes paired macro-replications and separate validation for aggregate
   comparison.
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

The frozen benchmark contains 20 macro-replications for each of
`RandomSearch` and `ArchiveBandSearch`. Optimisation-time estimates are search
information; validation-time estimates are separate reporting evidence. All
40 optimisation runs produced estimated-feasible recommendations, and 38 of
the 40 recommendations were feasible under separate validation. Pairwise
solver differences were heterogeneous. These results do not establish general
superiority of either solver.

## Published-reference consistency study

The published reference is:

> Kleijnen, J.P.C., van Beers, W.C.M., and van Nieuwenhuyse, I. (2010),
> "Constrained optimization in expensive simulation: Novel approach",
> *European Journal of Operational Research*, 202, 164--174.
> DOI: [10.1016/j.ejor.2009.05.002](https://doi.org/10.1016/j.ejor.2009.05.002).

The comparison uses the three distinct DOE-Kri-MP policies reported for the
fixed-\(m=10\) inventory experiment across the ten published
macro-replications:

- R1: \((s,Q)=(1043,70)\)
- R2: \((s,Q)=(1057,41)\)
- R3: \((s,Q)=(1046,59)\)

The policies are fixed before SBSO evaluation, and the study performs no SBSO
optimisation. Each policy is evaluated using 10 Monte Carlo replications of
30,000 periods under the frozen RNG protocol. For all three policies, the
published total-cost and stockout values fall within the corresponding SBSO
95% Monte Carlo intervals.

This is descriptive external numerical consistency only. It is not:

- reproduction of DOE-Kri-MP;
- exact Arena reproduction;
- exact implementation identity;
- a statistical equivalence test;
- proof of simulator correctness;
- evidence of solver superiority; or
- proof that the published policies are true optima.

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
it. Generated publication artifacts remain derived reporting assets rather
than primary stochastic evidence.
