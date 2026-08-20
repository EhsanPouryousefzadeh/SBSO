function attempt = runUALBSFocusedStudyAttempt(protocol, plannedRun)
%RUNUALBSFOCUSEDSTUDYATTEMPT Execute and normalize one frozen E1 cell.
%   Successful execution returns the unchanged E1-D evidence structure.
%   Only the two frozen Student-t dependency identifiers are converted to
%   an auditable failed first-attempt record. All other exceptions propagate.

try
    outputs = runUALBSFocusedStudyCell(protocol, plannedRun);
    evidence = normalizeUALBSFocusedStudyCellEvidence(outputs);
    attempt = evidence;
catch ME
    dependencyIdentifiers = [ ...
        "SBSO:runUALBSFocusedStudyCell:RequiredDependencyUnavailable"; ...
        "SBSO:normalizeUALBSFocusedStudyCellEvidence:RequiredDependencyUnavailable"];

    if ~any(string(ME.identifier) == dependencyIdentifiers)
        rethrow(ME);
    end

    attempt = struct();
    attempt.RunRecord = table();
    attempt.AttemptRecord = localDependencyAttemptRecord(plannedRun, ME);
end
end

function T = localDependencyAttemptRecord(plannedRun, exception)
record = struct();
record.AttemptId = string(plannedRun.AttemptId);
record.RunId = string(plannedRun.RunId);
record.PairId = string(plannedRun.PairId);
record.AttemptIndex = 1;
record.ExperimentStatus = "dependency-unavailable";
record.ErrorIdentifier = string(exception.identifier);
record.ErrorMessage = string(exception.message);
record.IsRetry = false;
T = struct2table(record, 'AsArray', true);
end
