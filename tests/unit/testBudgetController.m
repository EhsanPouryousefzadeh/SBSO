function tests = testBudgetController
%TESTBUDGETCONTROLLER Unit tests for sbso.budget.BudgetController.

tests = functiontests(localfunctions);

end

% -------------------------------------------------------------------------
% Constructor and initial state
% -------------------------------------------------------------------------

function testConstructorDefaults(testCase)

budget = sbso.budget.BudgetController();

testCase.verifyClass(budget, 'sbso.budget.BudgetController');

testCase.verifyEqual(budget.OptimisationReplicationsUsed, 0);
testCase.verifyEqual(budget.CandidateEvaluationsUsed, 0);
testCase.verifyEqual(budget.ValidationReplicationsUsed, 0);

testCase.verifyTrue(isfiniteOrInfScalar(budget.MaxOptimisationReplications));
testCase.verifyTrue(isfiniteOrInfScalar(budget.MaxCandidateEvaluations));
testCase.verifyTrue(isfiniteOrInfScalar(budget.MaxValidationReplications));

end

function testConstructorNameValueArguments(testCase)

metadata = struct('caseId', 'budget-test');

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 100, ...
    'MaxCandidateEvaluations', 5, ...
    'MaxValidationReplications', 40, ...
    'Metadata', metadata);

testCase.verifyEqual(budget.MaxOptimisationReplications, 100);
testCase.verifyEqual(budget.MaxCandidateEvaluations, 5);
testCase.verifyEqual(budget.MaxValidationReplications, 40);

testCase.verifyEqual(budget.OptimisationReplicationsUsed, 0);
testCase.verifyEqual(budget.CandidateEvaluationsUsed, 0);
testCase.verifyEqual(budget.ValidationReplicationsUsed, 0);

testCase.verifyEqual(budget.Metadata.caseId, 'budget-test');

end

% -------------------------------------------------------------------------
% Optimisation budget accounting
% -------------------------------------------------------------------------

function testCanEvaluateOptimisationReplications(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 100, ...
    'MaxCandidateEvaluations', 10);

testCase.verifyTrue(budget.canEvaluate(100));
testCase.verifyFalse(budget.canEvaluate(101));

budget.consume(60);

testCase.verifyEqual(budget.OptimisationReplicationsUsed, 60);
testCase.verifyEqual(budget.CandidateEvaluationsUsed, 1);
testCase.verifyEqual(budget.remaining(), 40);

testCase.verifyTrue(budget.canEvaluate(40));
testCase.verifyFalse(budget.canEvaluate(41));

end

function testConsumeOptimisationUpdatesCounters(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 100, ...
    'MaxCandidateEvaluations', 5);

budget.consume(20);
budget.consume(10);

testCase.verifyEqual(budget.OptimisationReplicationsUsed, 30);
testCase.verifyEqual(budget.CandidateEvaluationsUsed, 2);
testCase.verifyEqual(budget.remaining(), 70);

end

function testCandidateEvaluationLimit(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 100, ...
    'MaxCandidateEvaluations', 1);

testCase.verifyTrue(budget.canEvaluate(10));

budget.consume(10);

testCase.verifyEqual(budget.CandidateEvaluationsUsed, 1);
testCase.verifyFalse(budget.canEvaluate(1));
testCase.verifyTrue(budget.isExhausted());

end

function testOptimisationBudgetExhaustion(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 30, ...
    'MaxCandidateEvaluations', 10);

testCase.verifyFalse(budget.isExhausted());

budget.consume(30);

testCase.verifyEqual(budget.remaining(), 0);
testCase.verifyTrue(budget.isExhausted());
testCase.verifyFalse(budget.canEvaluate(1));

end

% -------------------------------------------------------------------------
% Validation budget accounting
% -------------------------------------------------------------------------

function testValidationBudgetAccounting(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 100, ...
    'MaxCandidateEvaluations', 5, ...
    'MaxValidationReplications', 40);

budget.consume(20);
budget.consume(10, 'Phase', 'validation');

testCase.verifyEqual(budget.OptimisationReplicationsUsed, 20);
testCase.verifyEqual(budget.CandidateEvaluationsUsed, 1);
testCase.verifyEqual(budget.ValidationReplicationsUsed, 10);

testCase.verifyEqual(budget.remaining(), 80);
testCase.verifyEqual(budget.remaining('validation'), 30);

end

function testCanEvaluateValidation(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxValidationReplications', 20);

testCase.verifyTrue(budget.canEvaluate(20, 'Phase', 'validation'));
testCase.verifyFalse(budget.canEvaluate(21, 'Phase', 'validation'));

budget.consume(15, 'Phase', 'validation');

testCase.verifyEqual(budget.ValidationReplicationsUsed, 15);
testCase.verifyEqual(budget.remaining('validation'), 5);

testCase.verifyTrue(budget.canEvaluate(5, 'Phase', 'validation'));
testCase.verifyFalse(budget.canEvaluate(6, 'Phase', 'validation'));

end

function testValidationExhaustion(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxValidationReplications', 10);

testCase.verifyFalse(budget.isExhausted('validation'));

budget.consume(10, 'Phase', 'validation');

testCase.verifyEqual(budget.remaining('validation'), 0);
testCase.verifyTrue(budget.isExhausted('validation'));

end

% -------------------------------------------------------------------------
% Tables and structs
% -------------------------------------------------------------------------

function testToTable(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 100, ...
    'MaxCandidateEvaluations', 5, ...
    'MaxValidationReplications', 40);

budget.consume(20);
budget.consume(10, 'Phase', 'validation');

T = budget.toTable();

testCase.verifyEqual(height(T), 1);

expectedVariables = { ...
    'MaxOptimisationReplications', ...
    'OptimisationReplicationsUsed', ...
    'OptimisationReplicationsRemaining', ...
    'MaxCandidateEvaluations', ...
    'CandidateEvaluationsUsed', ...
    'CandidateEvaluationsRemaining', ...
    'MaxValidationReplications', ...
    'ValidationReplicationsUsed', ...
    'ValidationReplicationsRemaining', ...
    'IsOptimisationExhausted', ...
    'IsValidationExhausted'};

for k = 1:numel(expectedVariables)
    testCase.verifyTrue( ...
        ismember(expectedVariables{k}, T.Properties.VariableNames), ...
        sprintf('Missing table variable: %s', expectedVariables{k}));
end

testCase.verifyEqual(T.OptimisationReplicationsUsed, 20);
testCase.verifyEqual(T.ValidationReplicationsUsed, 10);
testCase.verifyEqual(T.CandidateEvaluationsUsed, 1);

end

function testToStructIfAvailable(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 100, ...
    'MaxCandidateEvaluations', 5, ...
    'MaxValidationReplications', 40);

if ismethod(budget, 'toStruct')
    s = budget.toStruct();

    testCase.verifyTrue(isstruct(s));
    testCase.verifyEqual(s.maxOptimisationReplications, 100);
    testCase.verifyEqual(s.maxCandidateEvaluations, 5);
    testCase.verifyEqual(s.maxValidationReplications, 40);
    testCase.verifyEqual(s.optimisationReplicationsUsed, 0);
    testCase.verifyEqual(s.candidateEvaluationsUsed, 0);
    testCase.verifyEqual(s.validationReplicationsUsed, 0);
else
    testCase.verifyTrue(true);
end

end

% -------------------------------------------------------------------------
% Error handling
% -------------------------------------------------------------------------

function testInvalidConstructorArgumentsThrow(testCase)

expectAnyError(testCase, @() sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', -1));

expectAnyError(testCase, @() sbso.budget.BudgetController( ...
    'MaxCandidateEvaluations', -1));

expectAnyError(testCase, @() sbso.budget.BudgetController( ...
    'MaxValidationReplications', -1));

expectAnyError(testCase, @() sbso.budget.BudgetController( ...
    'Metadata', 123));

expectAnyError(testCase, @() sbso.budget.BudgetController( ...
    'MaxOptimisationReplications'));

end

function testInvalidReplicationCountThrows(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 100);

expectAnyError(testCase, @() budget.canEvaluate(0));
expectAnyError(testCase, @() budget.canEvaluate(-1));
expectAnyError(testCase, @() budget.canEvaluate(1.5));
expectAnyError(testCase, @() budget.consume(0));
expectAnyError(testCase, @() budget.consume(-1));
expectAnyError(testCase, @() budget.consume(1.5));

end

function testInvalidPhaseThrows(testCase)

budget = sbso.budget.BudgetController();

expectAnyError(testCase, @() budget.canEvaluate(1, 'Phase', 'bad-phase'));
expectAnyError(testCase, @() budget.consume(1, 'Phase', 'bad-phase'));
expectAnyError(testCase, @() budget.remaining('bad-phase'));
expectAnyError(testCase, @() budget.isExhausted('bad-phase'));

end

function testBudgetExceededThrows(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 10, ...
    'MaxCandidateEvaluations', 5, ...
    'MaxValidationReplications', 8);

expectAnyError(testCase, @() budget.consume(11));
expectAnyError(testCase, @() budget.consume(9, 'Phase', 'validation'));

budget.consume(10);

expectAnyError(testCase, @() budget.consume(1));

end

function testCandidateLimitExceededThrows(testCase)

budget = sbso.budget.BudgetController( ...
    'MaxOptimisationReplications', 100, ...
    'MaxCandidateEvaluations', 1);

budget.consume(10);

expectAnyError(testCase, @() budget.consume(10));

end

% -------------------------------------------------------------------------
% Local helpers
% -------------------------------------------------------------------------

function tf = isfiniteOrInfScalar(x)

tf = isnumeric(x) && isscalar(x) && ~isnan(x) && x >= 0;

end

function expectAnyError(testCase, fhandle)

didThrow = false;

try
    fhandle();
catch ME
    didThrow = true;
    testCase.verifyClass(ME, 'MException');
    testCase.verifyNotEmpty(ME.message);
end

testCase.verifyTrue(didThrow, 'Expected an error, but no error was thrown.');

end
