function verify_airbus_ntn_ran_ml_sizing()
%VERIFY_AIRBUS_NTN_RAN_ML_SIZING Validate generated engineering results.

projectRoot = fileparts(mfilename("fullpath"));
resultFile = fullfile( ...
    projectRoot, "results", "airbus_ntn_ran_ml_results.mat");
modelFile = fullfile( ...
    projectRoot, "results", "airbus_ntn_ran_ml_models.mat");

assert(isfile(resultFile), "Run run_airbus_ntn_ran_ml_sizing first.");
assert(isfile(modelFile), "The trained model file is missing.");

saved = load(resultFile, "results");
results = saved.results;
dataset = results.Dataset;
summary = results.EngineeringSummary;

assert(height(dataset) == 11205, ...
    "Expected 8,237 valid TV rows and 2 x 1,484 Ethiopia e-service rows.");
assert(all(dataset.Country(dataset.ServiceID > 1) == "Ethiopia"), ...
    "Telemedicine and e-learning must be limited to Ethiopia.");
assert(max(dataset.Availability_percent) <= 99.7 + 1e-9, ...
    "End-to-end availability must not exceed the report limit.");

activeTransponders = summary.Value( ...
    summary.Metric == "Active transponders required");
assert(round(activeTransponders) == 43, ...
    "The report resource check must require 43 active transponders.");

assert(~any(ismissing(dataset.BestMCS)), ...
    "The best-MCS labels contain missing values.");
assert(all(isfinite(dataset.RequiredEIRP_dBW)), ...
    "Required EIRP contains nonfinite values.");

pngFiles = dir(fullfile(projectRoot, "results", "*.png"));
figFiles = dir(fullfile(projectRoot, "results", "*.fig"));
assert(numel(pngFiles) == 7, "Expected seven MATLAB PNG figures.");
assert(numel(figFiles) == 7, "Expected seven editable MATLAB FIG files.");

fprintf("Verification passed: report assumptions, 43-transponder check, ");
fprintf("dataset integrity, models, and 14 figure files.\n");
end
