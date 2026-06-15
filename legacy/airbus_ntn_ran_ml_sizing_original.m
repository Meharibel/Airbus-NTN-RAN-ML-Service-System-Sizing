
%% Airbus NTN Service/System Sizing with ML/ AI-RAN Features
% This script reads the Airbus internship workbook and turns the classical
% satellite service-sizing/link-budget data into an ML workflow.
%
% ML inputs:
%   elevation angle, path loss, rain fade, G/T, EIRP, bandwidth, current MCS,
%   beam/location, population/service demand, C/N, and C/I.
%
% ML outputs:
%   1. Best MCS classification
%   2. Required fade margin regression
%   3. Required EIRP regression
%   4. Capacity prediction regression
%   5. Availability prediction regression
%   6. Beam/resource allocation classification
%   7. Service feasibility risk classification
%
% Why ensemble trees?
%   The workbook data is tabular, nonlinear, threshold-driven, and partly
%   rule-based. Boosted/bagged tree ensembles are a strong first choice for
%   this kind of engineering ML before moving to deep learning.

clear; clc; close all;
rng(19);

%% Workbook path
workbookPath = "C:\Users\melesm1\Downloads\SerivceSystemSizing_V6_Fullcoverage (2).xlsx";
if ~isfile(workbookPath)
    [fileName, fileDir] = uigetfile("*.xlsx", "Select Airbus service sizing workbook");
    workbookPath = string(fullfile(fileDir, fileName));
end

%% Read workbook-derived engineering data
coverage = readCoverageSheet(workbookPath);
systemData = readSystemData(workbookPath);
waveform = readWaveformData(workbookPath);
serviceData = readServiceDemand(workbookPath);

coverage = coverage(~isnan(coverage.Lat) & ~isnan(coverage.Long) ...
    & ~isnan(coverage.Elevation_deg) & ~isnan(coverage.FreeSpaceLoss_dB), :);

%% Build one ML sample per coverage point and service type
numLocations = height(coverage);
numServices = height(serviceData);
totalPopulation = sum(coverage.Population, "omitnan");

rows = numLocations * numServices;

Elevation_deg = zeros(rows, 1);
PathLoss_dB = zeros(rows, 1);
RainFade_dB = zeros(rows, 1);
RxGT_dBK = zeros(rows, 1);
EIRP_dBW = zeros(rows, 1);
Bandwidth_MHz = zeros(rows, 1);
CurrentMCSIndex = zeros(rows, 1);
Latitude_deg = zeros(rows, 1);
Longitude_deg = zeros(rows, 1);
Azimuth_deg = zeros(rows, 1);
AngularSeparation_deg = zeros(rows, 1);
Population = zeros(rows, 1);
ServiceDemand_Mbps = zeros(rows, 1);
CN_dB = zeros(rows, 1);
CI_dB = zeros(rows, 1);
ServiceID = zeros(rows, 1);

BestMCS = strings(rows, 1);
BestMCSIndex = zeros(rows, 1);
RequiredFadeMargin_dB = zeros(rows, 1);
RequiredEIRP_dBW = zeros(rows, 1);
PredictedCapacity_Mbps = zeros(rows, 1);
Availability_percent = zeros(rows, 1);
ResourceAllocation = strings(rows, 1);
FeasibilityRisk = strings(rows, 1);

designMargin_dB = 0.3;
implementationLoss_dB = 0.8;
symbolRate_Hz = systemData.Bandwidth_MHz * 1e6 / (1 + systemData.RollOff);
noiseBandwidth_Hz = systemData.Bandwidth_MHz * 1e6;

% The workbook has a reference/current selected MCS. If unavailable, use a
% middle-order MCS as the baseline input feature.
currentMCSIndex = find(strcmpi(strtrim(waveform.MCS), strtrim(systemData.CurrentMCS)), 1);
if isempty(currentMCSIndex)
    currentMCSIndex = ceil(height(waveform) / 2);
end

row = 0;
for i = 1:numLocations
    for s = 1:numServices
        row = row + 1;

        gasLoss = coverage.GasAtten_dB(i);
        cloudLoss = coverage.CloudAtten_dB(i);
        rain996 = coverage.RainFade996_dB(i);
        rain9972 = coverage.RainFade9972_dB(i);
        rain998 = coverage.RainFade998_dB(i);
        clearLoss = coverage.FreeSpaceLoss_dB(i) + gasLoss + cloudLoss;
        rainyLoss = clearLoss + rain998 + implementationLoss_dB;

        demandShare = coverage.Population(i) / totalPopulation;
        demandMbps = serviceData.AggregateDemand_Mbps(s) * demandShare;

        rxGT = serviceData.RxGT_dBK(s);
        eirp = systemData.TransponderEIRP_dBW;
        cn = eirp + rxGT - rainyLoss + 228.6 - 10*log10(noiseBandwidth_Hz);
        esnoClear = eirp + rxGT - clearLoss + 228.6 - 10*log10(symbolRate_Hz);

        feasibleMcs = find(waveform.RequiredEsNo_dB <= esnoClear - rain998 - designMargin_dB);
        if isempty(feasibleMcs)
            bestIdx = 1;
        else
            bestIdx = feasibleMcs(end);
        end

        requiredFade = rain998 + designMargin_dB;
        requiredEirp = waveform.RequiredEsNo_dB(bestIdx) ...
            + 10*log10(symbolRate_Hz) ...
            - rxGT ...
            + clearLoss + rain998 + implementationLoss_dB ...
            - 228.6 + designMargin_dB;

        capacityMbps = waveform.BitsPerSymbol(bestIdx) * symbolRate_Hz / 1e6;
        availableFadeMargin = esnoClear - waveform.RequiredEsNo_dB(bestIdx) - designMargin_dB;
        availability = estimateAvailability(availableFadeMargin, rain996, rain9972, rain998);

        loadRatio = demandMbps / max(capacityMbps, 1e-6);
        ci = systemData.TransponderCIM_dB - 3.0 * min(loadRatio, 2.0);
        allocation = resourceClass(loadRatio, availability);
        risk = riskClass(loadRatio, availability, availableFadeMargin - rain998);

        Elevation_deg(row) = coverage.Elevation_deg(i);
        PathLoss_dB(row) = coverage.FreeSpaceLoss_dB(i);
        RainFade_dB(row) = rain998;
        RxGT_dBK(row) = rxGT;
        EIRP_dBW(row) = eirp;
        Bandwidth_MHz(row) = systemData.Bandwidth_MHz;
        CurrentMCSIndex(row) = currentMCSIndex;
        Latitude_deg(row) = coverage.Lat(i);
        Longitude_deg(row) = coverage.Long(i);
        Azimuth_deg(row) = coverage.Azimuth_deg(i);
        AngularSeparation_deg(row) = coverage.AngularSeparation_deg(i);
        Population(row) = coverage.Population(i);
        ServiceDemand_Mbps(row) = demandMbps;
        CN_dB(row) = cn;
        CI_dB(row) = ci;
        ServiceID(row) = s;

        BestMCS(row) = waveform.MCS(bestIdx);
        BestMCSIndex(row) = bestIdx;
        RequiredFadeMargin_dB(row) = requiredFade;
        RequiredEIRP_dBW(row) = requiredEirp;
        PredictedCapacity_Mbps(row) = capacityMbps;
        Availability_percent(row) = availability;
        ResourceAllocation(row) = allocation;
        FeasibilityRisk(row) = risk;
    end
end

X = table(Elevation_deg, PathLoss_dB, RainFade_dB, RxGT_dBK, EIRP_dBW, ...
    Bandwidth_MHz, CurrentMCSIndex, Latitude_deg, Longitude_deg, ...
    Azimuth_deg, AngularSeparation_deg, Population, ServiceDemand_Mbps, ...
    CN_dB, CI_dB, ServiceID);

Y = table(categorical(BestMCS), BestMCSIndex, RequiredFadeMargin_dB, ...
    RequiredEIRP_dBW, PredictedCapacity_Mbps, Availability_percent, ...
    categorical(ResourceAllocation), categorical(FeasibilityRisk), ...
    'VariableNames', {'BestMCS', 'BestMCSIndex', 'RequiredFadeMargin_dB', ...
    'RequiredEIRP_dBW', 'PredictedCapacity_Mbps', 'Availability_percent', ...
    'ResourceAllocation', 'FeasibilityRisk'});

%% Train/test split
cv = cvpartition(height(X), "HoldOut", 0.25);
XTrain = X(training(cv), :);
XTest = X(test(cv), :);
YTrain = Y(training(cv), :);
YTest = Y(test(cv), :);

treeTemplate = templateTree("MinLeafSize", 20);

% Classification outputs
modelBestMCS = fitcensemble(XTrain, YTrain.BestMCS, ...
    "Method", "Bag", "NumLearningCycles", 180, "Learners", treeTemplate);
modelResource = fitcensemble(XTrain, YTrain.ResourceAllocation, ...
    "Method", "Bag", "NumLearningCycles", 180, "Learners", treeTemplate);
modelRisk = fitcensemble(XTrain, YTrain.FeasibilityRisk, ...
    "Method", "Bag", "NumLearningCycles", 180, "Learners", treeTemplate);

% Regression outputs
modelFadeMargin = fitrensemble(XTrain, YTrain.RequiredFadeMargin_dB, ...
    "Method", "LSBoost", "NumLearningCycles", 220, ...
    "Learners", treeTemplate, "LearnRate", 0.05);
modelRequiredEIRP = fitrensemble(XTrain, YTrain.RequiredEIRP_dBW, ...
    "Method", "LSBoost", "NumLearningCycles", 220, ...
    "Learners", treeTemplate, "LearnRate", 0.05);
modelCapacity = fitrensemble(XTrain, YTrain.PredictedCapacity_Mbps, ...
    "Method", "LSBoost", "NumLearningCycles", 220, ...
    "Learners", treeTemplate, "LearnRate", 0.05);
modelAvailability = fitrensemble(XTrain, YTrain.Availability_percent, ...
    "Method", "LSBoost", "NumLearningCycles", 220, ...
    "Learners", treeTemplate, "LearnRate", 0.05);

%% Evaluate models
predBestMCS = predict(modelBestMCS, XTest);
predResource = predict(modelResource, XTest);
predRisk = predict(modelRisk, XTest);

predFade = predict(modelFadeMargin, XTest);
predEIRP = predict(modelRequiredEIRP, XTest);
predCapacity = predict(modelCapacity, XTest);
predAvailability = predict(modelAvailability, XTest);

accBestMCS = mean(predBestMCS == YTest.BestMCS);
accResource = mean(predResource == YTest.ResourceAllocation);
accRisk = mean(predRisk == YTest.FeasibilityRisk);

rmseFade = rmse(predFade, YTest.RequiredFadeMargin_dB);
rmseEIRP = rmse(predEIRP, YTest.RequiredEIRP_dBW);
rmseCapacity = rmse(predCapacity, YTest.PredictedCapacity_Mbps);
rmseAvailability = rmse(predAvailability, YTest.Availability_percent);

fprintf("Airbus NTN sizing ML models\n");
fprintf("---------------------------\n");
fprintf("Samples built from workbook : %d\n", height(X));
fprintf("Best MCS accuracy           : %.2f %%\n", 100*accBestMCS);
fprintf("Resource allocation accuracy: %.2f %%\n", 100*accResource);
fprintf("Feasibility risk accuracy   : %.2f %%\n", 100*accRisk);
fprintf("Fade margin RMSE            : %.3f dB\n", rmseFade);
fprintf("Required EIRP RMSE          : %.3f dB\n", rmseEIRP);
fprintf("Capacity RMSE               : %.3f Mbps\n", rmseCapacity);
fprintf("Availability RMSE           : %.4f %%\n\n", rmseAvailability);

%% Example prediction from one coverage point
exampleIndex = 100;
exampleInput = X(exampleIndex, :);
fprintf("Example AI-RAN prediction for workbook location %d\n", exampleIndex);
fprintf("--------------------------------------------------\n");
fprintf("Elevation                 : %.2f deg\n", exampleInput.Elevation_deg);
fprintf("Path loss                 : %.2f dB\n", exampleInput.PathLoss_dB);
fprintf("Rain fade                 : %.2f dB\n", exampleInput.RainFade_dB);
fprintf("C/N                       : %.2f dB\n", exampleInput.CN_dB);
fprintf("C/I                       : %.2f dB\n", exampleInput.CI_dB);
fprintf("Predicted best MCS        : %s\n", string(predict(modelBestMCS, exampleInput)));
fprintf("Required fade margin      : %.2f dB\n", predict(modelFadeMargin, exampleInput));
fprintf("Required EIRP             : %.2f dBW\n", predict(modelRequiredEIRP, exampleInput));
fprintf("Predicted capacity        : %.2f Mbps\n", predict(modelCapacity, exampleInput));
fprintf("Predicted availability    : %.3f %%\n", predict(modelAvailability, exampleInput));
fprintf("Resource allocation       : %s\n", string(predict(modelResource, exampleInput)));
fprintf("Service feasibility risk  : %s\n", string(predict(modelRisk, exampleInput)));

%% Plots
figure("Name", "Best MCS Confusion Matrix");
confusionchart(YTest.BestMCS, predBestMCS);
title("Best MCS Classification from Airbus NTN Sizing Data");

figure("Name", "Required EIRP Prediction");
scatter(YTest.RequiredEIRP_dBW, predEIRP, 12, "filled");
grid on; axis equal;
xlabel("Workbook-derived required EIRP, dBW");
ylabel("ML predicted required EIRP, dBW");
title(sprintf("Required EIRP Prediction, RMSE = %.2f dB", rmseEIRP));
hold on;
lims = [min([YTest.RequiredEIRP_dBW; predEIRP]), max([YTest.RequiredEIRP_dBW; predEIRP])];
plot(lims, lims, "k--", "LineWidth", 1.2);
xlim(lims); ylim(lims);

figure("Name", "Availability Prediction");
scatter(YTest.Availability_percent, predAvailability, 12, "filled");
grid on; axis equal;
xlabel("Workbook-derived availability, %");
ylabel("ML predicted availability, %");
title(sprintf("Availability Prediction, RMSE = %.3f %%", rmseAvailability));
hold on;
lims = [min([YTest.Availability_percent; predAvailability]), ...
    max([YTest.Availability_percent; predAvailability])];
plot(lims, lims, "k--", "LineWidth", 1.2);
xlim(lims); ylim(lims);

figure("Name", "Feature Importance for Required EIRP");
importance = predictorImportance(modelRequiredEIRP);
bar(importance);
grid on;
xticks(1:numel(importance));
xticklabels(X.Properties.VariableNames);
xtickangle(45);
ylabel("Importance");
title("Feature Importance: Required EIRP Model");

%% Save models for later use
models = struct();
models.BestMCS = modelBestMCS;
models.RequiredFadeMargin = modelFadeMargin;
models.RequiredEIRP = modelRequiredEIRP;
models.Capacity = modelCapacity;
models.Availability = modelAvailability;
models.ResourceAllocation = modelResource;
models.FeasibilityRisk = modelRisk;
models.WaveformTable = waveform;
models.SystemData = systemData;
save("airbus_ntn_ran_ml_models.mat", "models");

%% Local functions
function coverage = readCoverageSheet(workbookPath)
    raw = readcell(workbookPath, "Sheet", "Coverage Area");
    data = raw(3:end, :);

    coverage = table();
    coverage.Description = string(data(:,1));
    coverage.Lat = toNumeric(data(:,2));
    coverage.Long = toNumeric(data(:,3));
    coverage.Country = string(data(:,4));
    coverage.Population = toNumeric(data(:,5));
    coverage.Altitude_km = toNumeric(data(:,6));
    coverage.Azimuth_deg = toNumeric(data(:,7));
    coverage.Elevation_deg = toNumeric(data(:,8));
    coverage.AngularSeparation_deg = toNumeric(data(:,9));
    coverage.PathLength_km = toNumeric(data(:,10));
    coverage.R001 = toNumeric(data(:,11));
    coverage.GasAtten_dB = toNumeric(data(:,12));
    coverage.RainFade996_dB = toNumeric(data(:,13));
    coverage.RainFade9972_dB = toNumeric(data(:,14));
    coverage.RainFade998_dB = toNumeric(data(:,15));
    coverage.CloudAtten_dB = toNumeric(data(:,16));
    coverage.FreeSpaceLoss_dB = toNumeric(data(:,17));
end

function systemData = readSystemData(workbookPath)
    systemData = struct();
    systemData.NumCarriers = readScalar(workbookPath, "System Data", "C6");
    systemData.TransponderCIM_dB = readScalar(workbookPath, "System Data", "C8");
    systemData.EIRPDensity_dBWPerMHz = readScalar(workbookPath, "System Data", "C9");
    systemData.Bandwidth_MHz = readScalar(workbookPath, "System Data", "C13");
    systemData.TransponderEIRP_dBW = readScalar(workbookPath, "System Data", "C14");
    systemData.RollOff = readScalar(workbookPath, "System Data", "I9");
    systemData.CurrentMCS = string(readScalar(workbookPath, ...
        "Clear Sky requirements", "P16"));
end

function waveform = readWaveformData(workbookPath)
    raw = readcell(workbookPath, "Sheet", "Waveform Data");
    rows = 4:size(raw,1);

    reqEsNo = toNumeric(raw(rows,4));
    mcs = string(raw(rows,5));
    bitsPerSymbol = toNumeric(raw(rows,6));

    valid = ~ismissing(mcs) & strlength(strtrim(mcs)) > 0 ...
        & ~isnan(reqEsNo) & ~isnan(bitsPerSymbol);

    waveform = table();
    waveform.RequiredEsNo_dB = reqEsNo(valid);
    waveform.MCS = strtrim(mcs(valid));
    waveform.BitsPerSymbol = bitsPerSymbol(valid);

    [~, order] = sort(waveform.RequiredEsNo_dB);
    waveform = waveform(order, :);
end

function serviceData = readServiceDemand(workbookPath)
    services = ["TV"; "Telemedicine"; "E-Learning"];
    demand = [
        readScalarNumeric(workbookPath, "Clear Sky requirements", "D21");
        readScalarNumeric(workbookPath, "Clear Sky requirements", "E21");
        readScalarNumeric(workbookPath, "Clear Sky requirements", "F21")];

    gtTv = readScalarNumeric(workbookPath, "Clear Sky requirements", "M7");
    gtEServices = readScalarNumeric(workbookPath, "Clear Sky requirements", "N7");
    rxGT = [gtTv; gtEServices; gtEServices];

    serviceData = table(services, demand, rxGT, ...
        'VariableNames', {'Service', 'AggregateDemand_Mbps', 'RxGT_dBK'});
end

function value = readScalarNumeric(workbookPath, sheetName, rangeName)
    rawValue = readScalar(workbookPath, sheetName, rangeName);
    if isnumeric(rawValue)
        value = double(rawValue(1));
    else
        value = str2double(string(rawValue));
    end
end

function value = readScalar(workbookPath, sheetName, rangeName)
    raw = readcell(workbookPath, "Sheet", sheetName, "Range", rangeName);
    value = NaN;
    if ~iscell(raw)
        value = raw;
        return;
    end

    for i = 1:numel(raw)
        candidate = raw{i};
        if ~(isnumeric(candidate) && isscalar(candidate) && isnan(candidate)) ...
                && ~(isstring(candidate) && ismissing(candidate)) ...
                && ~(ischar(candidate) && isempty(candidate))
            value = candidate;
            return;
        end
    end
end

function x = toNumeric(cells)
    x = nan(numel(cells), 1);
    for i = 1:numel(cells)
        v = cells{i};
        if isnumeric(v) && isscalar(v)
            x(i) = v;
        elseif isstring(v) || ischar(v)
            parsed = str2double(string(v));
            if ~isnan(parsed)
                x(i) = parsed;
            end
        end
    end
end

function availability = estimateAvailability(availableFadeMargin, rain996, rain9972, rain998)
    if availableFadeMargin >= rain998
        availability = 99.8;
    elseif availableFadeMargin >= rain9972
        availability = 99.72;
    elseif availableFadeMargin >= rain996
        availability = 99.6;
    else
        availability = 99.0 + 0.6 * max(0, availableFadeMargin) / max(rain996, 1e-6);
    end
end

function allocation = resourceClass(loadRatio, availability)
    if loadRatio > 1.0 || availability < 99.6
        allocation = "Critical";
    elseif loadRatio > 0.75
        allocation = "High";
    elseif loadRatio > 0.35
        allocation = "Medium";
    else
        allocation = "Low";
    end
end

function risk = riskClass(loadRatio, availability, postRainMargin)
    if loadRatio > 1.0 || availability < 99.6 || postRainMargin < 0
        risk = "High";
    elseif loadRatio > 0.75 || availability < 99.72 || postRainMargin < 1.5
        risk = "Medium";
    else
        risk = "Low";
    end
end

function e = rmse(prediction, truth)
    e = sqrt(mean((prediction - truth).^2, "omitnan"));
end
