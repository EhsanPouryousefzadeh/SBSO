# Reproducibility

## Scope

This document separates current SBSO software verification from reconstruction of the archived UALBS--ArchiveBandSearch focused study.

Current software verification uses the source, examples, and tests in the checked-out repository revision. Historical focused-study reconstruction is a separate procedure and requires the separately distributed frozen evidence package.

The curated reviewer/public repository intentionally has a short Git history that is independent of the private development repository. It does not reproduce the private development Git history. Historical development commit identifiers recorded below are provenance identifiers for the archived evidence chain; they are not expected to resolve as Git objects in the curated reviewer/public repository and must not be interpreted as public-release commits.

## Software setup

Start MATLAB in the repository root and run:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
```

## Current software verification

### Test suite

Run all unit and integration tests from the repository root:

```matlab
addpath(fullfile(pwd, 'scripts'));
results = runAllTests();
```

Test results must be assessed from the returned `matlab.unittest.TestResult` array for the checked-out revision and execution environment.

### Common workflow verification

The noisy-quadratic conformance runner executes the common optimisation and separate-validation workflow for all five solvers:

```matlab
addpath(fullfile(pwd, 'scripts'));
setupPath;
addpath(fullfile(pwd, 'examples', 'noisyQuadratic'));
conformance = run_noisy_quadratic_common_workflow_conformance();
```

This is software-conformance evidence for evaluation mediation, budget and archive accounting, validation separation, and normalised in-memory records. The associated [conformance](../tests/integration/testNoisyQuadraticCommonWorkflowConformance.m) and [export reconstruction](../tests/integration/testNoisyQuadraticCommonWorkflowConformanceExport.m) integration tests exercise those contracts. The executions are not empirical macro-replications and do not rank solver performance.

## Historical focused UALBS study

### Reference environment

The archived empirical evidence records the MATLAB and toolbox environment used for execution. Its manifest identifies MATLAB R2026a Update 4 on Windows `win64`. Exact aggregation reconstruction currently checks the complete recorded MATLAB, toolbox, and environment fingerprint; the evidence manifest is the authoritative detailed record.

Statistics and Machine Learning Toolbox supplies `tinv` for the archived study's Student-t validation uncertainty reporting. It also supplies `bayesopt`, used by `GaussianProcessBO`. No minimum MATLAB release is claimed.

### Evidence package

The archived UALBS--ArchiveBandSearch study uses two directories:

```text
sbso-ualbs-abs-focused-empirical-v1/
sbso-ualbs-abs-focused-derived-v1/
```

The empirical directory contains the source evidence and its manifest. The derived directory contains `derivedEvidence.mat`, which is the authoritative derived record, and these seven reporting representations:

- `metric_definitions.csv`
- `diagnostic_definitions.csv`
- `run_table.csv`
- `aggregate_table.csv`
- `paired_delta_table.csv`
- `paired_delta_summary_table.csv`
- `status_frequency_table.csv`

Optimisation-time and validation-time information remain separate in the archived records. Both evidence directories must remain unchanged, and reproduction must use them as read-only inputs rather than regenerate them.

The current software source, tests, and documentation are maintained in the Git repository. The archived empirical and derived evidence is deliberately not part of the normal toolbox source repository. The two evidence directories should be distributed as one separately versioned evidence package containing both directories, with package-integrity information such as checksums. No public evidence-package location is currently specified by this repository.

### Provenance

| Role | Historical development commit |
| --- | --- |
| Raw study evidence | `c728f5a2a89b5ed36b84f5c936b028e774eccc5b` |
| Aggregation implementation | `cb9ad82e8d22e0df40da647b32c56bb47a90cb8c` |
| Derived-evidence persistence | `e3b309db1d0ab6f67508c71c39d9d85696051df0` |

These identifiers describe historical empirical-study provenance. They are not solver-version, performance, or public-release claims.

The curated reviewer/public repository has an intentionally independent Git history. Therefore these historical private-development commits are not expected to be reachable from the curated repository with commands such as `git rev-parse`, `git cat-file`, or `git show`. Historical development-object verification belongs to the separately preserved empirical provenance record rather than to the curated repository's Git history.

### Reconstructing the reported tables

The following procedure reconstructs the seven archived scientific tables using the aggregation implementation in the currently checked-out repository and compares them with the authoritative `derivedEvidence.mat` supplied in the external evidence package.

Run it from the repository root after replacing `<path-to-evidence-package>` with the local package location. Git must be available on the command line because `aggregateUALBSFocusedStudyOfficial` records the current repository `HEAD`. This procedure deliberately does not attempt to resolve historical private-development commits from the curated repository, and those historical commits do not need to be locally resolvable.

```matlab
repoRoot = pwd;
packageRoot = '<path-to-evidence-package>';

sourceRoot = fullfile(packageRoot, ...
    'sbso-ualbs-abs-focused-empirical-v1');

derivedRoot = fullfile(packageRoot, ...
    'sbso-ualbs-abs-focused-derived-v1');

addpath(fullfile(repoRoot, 'scripts'));
setupPath;
addpath(fullfile(repoRoot, 'examples', 'ualbsFocusedStudy'));

fresh = aggregateUALBSFocusedStudyOfficial(sourceRoot);

loaded = load(fullfile(derivedRoot, 'derivedEvidence.mat'), ...
    'derivedEvidence');

archived = loaded.derivedEvidence;

tableNames = { ...
    'MetricDefinitionTable'; ...
    'DiagnosticDefinitionTable'; ...
    'RunTable'; ...
    'AggregateTable'; ...
    'PairedDeltaTable'; ...
    'PairedDeltaSummaryTable'; ...
    'StatusFrequencyTable'};

for k = 1:numel(tableNames)
    name = tableNames{k};

    assert(isequaln(fresh.(name), archived.(name)), ...
        '%s differs from the archived derived evidence.', name);
end

fprintf('All seven archived tables reconstruct exactly.\n');
```

Successful completion establishes exact equality of the seven reconstructed scientific tables with the authoritative tables stored in the supplied `derivedEvidence.mat`, under the checked environment and evidence package.

It does not by itself establish that the currently checked-out aggregation source file is byte-identical to the historical private-development aggregation implementation. That is a separate historical provenance question.

`auditUALBSFocusedStudyOfficialDerived` is excluded from the normal curated software repository because its stronger provenance checks require recorded private-development history and stored operational provenance. Its operational use belongs with the separate evidence/private-provenance materials, not the normal public reconstruction workflow.

### Integrity verification

Verify the checksums supplied with the release evidence package before reconstruction. During reconstruction, `aggregateUALBSFocusedStudyOfficial` verifies the empirical directory layout, the recorded environment, and the byte count and SHA-256 digest of each source attempt against the evidence manifest. The seven `isequaln` comparisons then establish exact equality between the reconstructed scientific tables and `derivedEvidence.mat`. The CSV files are reporting representations rather than the authoritative comparison target.

The reconstruction block does not call the study runner or the derived-evidence writer and does not write to either evidence directory.

## Reproducibility boundaries

Current software verification and historical empirical-study provenance are distinct. Verification of the current software release uses the checked-out source tree and its retained test suite. Reconstruction of the archived focused-study tables requires the complete external evidence package and an environment satisfying the evidence checks. The curated reviewer/public repository does not reproduce the private development Git history, so historical development commit identifiers are documentary provenance rather than locally resolvable public Git objects. The archived results support only the recorded study design and finite-sample outputs. They do not establish global optimality, exact convergence, certified Lipschitz bounds, confidence-bound semantics for the UALBS acquisition, statistical superiority, or general solver superiority.
