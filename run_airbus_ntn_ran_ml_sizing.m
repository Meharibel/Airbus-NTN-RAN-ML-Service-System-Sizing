function results = run_airbus_ntn_ran_ml_sizing(workbookPath)
%RUN_AIRBUS_NTN_RAN_ML_SIZING Train report-aligned NTN sizing models.
%
% The workflow implements the East Africa DVB-S2 sizing assumptions from
% the internship report and the supplied engineering workbook. Generated
% figures are exported directly from MATLAB.

projectRoot = fileparts(mfilename("fullpath"));
addpath(fullfile(projectRoot, "src"));

if nargin < 1 || strlength(string(workbookPath)) == 0
    workbookPath = fullfile( ...
        projectRoot, "data", "ServiceSystemSizing_V6_Fullcoverage.xlsx");
end
workbookPath = string(workbookPath);
if ~isfile(workbookPath)
    error("Sizing workbook not found: %s", workbookPath);
end

outputDirectory = fullfile(projectRoot, "results");
if ~exist(outputDirectory, "dir")
    mkdir(outputDirectory);
end

configuration = struct();
configuration.RandomSeed = 19;
configuration.HoldoutFraction = 0.25;
configuration.ClassificationCycles = 180;
configuration.RegressionCycles = 220;
configuration.MinimumLeafSize = 20;
configuration.RegressionLearningRate = 0.05;

rng(configuration.RandomSeed, "twister");
source = load_airbus_sizing_workbook(workbookPath);
[dataset, engineeringSummary] = build_ntn_sizing_dataset(source);
[models, metrics, predictions, split] = train_ntn_sizing_models( ...
    dataset, configuration);

writetable(dataset, fullfile(outputDirectory, "ntn_sizing_dataset.csv"));
writetable(engineeringSummary, ...
    fullfile(outputDirectory, "engineering_summary.csv"));
writetable(metrics, fullfile(outputDirectory, "model_metrics.csv"));

modelFile = fullfile(outputDirectory, "airbus_ntn_ran_ml_models.mat");
save(modelFile, "models", "metrics", "source", "configuration", "-v7.3");

plot_ntn_sizing_results( ...
    dataset, models, predictions, split, engineeringSummary, ...
    outputDirectory);

results = struct();
results.WorkbookPath = workbookPath;
results.Dataset = dataset;
results.EngineeringSummary = engineeringSummary;
results.Metrics = metrics;
results.Predictions = predictions;
results.Split = split;
results.OutputDirectory = outputDirectory;
save(fullfile(outputDirectory, "airbus_ntn_ran_ml_results.mat"), ...
    "results", "-v7.3");

fprintf("\nEast Africa NTN/RAN ML sizing completed.\n");
fprintf("Workbook grid points       : %d\n", height(source.Coverage));
fprintf("Valid location/service rows: %d\n", height(dataset));
fprintf("Report transponder check   : %.2f equivalents -> %d active\n", ...
    engineeringSummary.Value( ...
        engineeringSummary.Metric == "Total transponder equivalents"), ...
    round(engineeringSummary.Value( ...
        engineeringSummary.Metric == "Active transponders required")));
fprintf("Maximum workbook EIRP      : %.2f dBW\n", ...
    max(source.Coverage.WorkbookRequiredEIRP_dBW, [], "omitnan"));
fprintf("Results directory          : %s\n\n", outputDirectory);
disp(metrics);
end
