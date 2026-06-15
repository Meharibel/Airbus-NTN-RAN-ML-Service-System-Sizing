function plot_ntn_sizing_results( ...
    dataset, models, predictions, split, engineeringSummary, outputDirectory)
%PLOT_NTN_SIZING_RESULTS Export report-aligned MATLAB figures.

testData = dataset(split.TestMask, :);

figureHandle = figure(Visible="off", Color="white", ...
    Position=[100 100 1150 720]);
confusionchart(testData.BestMCS, predictions.BestMCS, ...
    RowSummary="row-normalized", ColumnSummary="off");
title("Best DVB-S2 MCS Classification");
export_figure(figureHandle, outputDirectory, ...
    "best_mcs_confusion_matrix");

figureHandle = figure(Visible="off", Color="white", ...
    Position=[100 100 760 620]);
scatter(testData.RequiredEIRP_dBW, predictions.RequiredEIRP, ...
    14, testData.RainFade_dB, "filled");
hold on;
limits = data_limits( ...
    testData.RequiredEIRP_dBW, predictions.RequiredEIRP);
plot(limits, limits, "k--", LineWidth=1.2);
axis equal;
xlim(limits);
ylim(limits);
grid on;
colorbar;
xlabel("Engineering required EIRP (dBW)");
ylabel("ML-predicted required EIRP (dBW)");
title("Required EIRP Prediction");
apply_style(gca);
export_figure(figureHandle, outputDirectory, ...
    "required_eirp_prediction");

tv = dataset(dataset.ServiceID == 1, :);
figureHandle = figure(Visible="off", Color="white", ...
    Position=[100 100 760 620]);
scatter(tv.WorkbookReferenceEIRP_dBW, tv.RequiredEIRP_dBW, ...
    12, tv.RainFade_dB, "filled");
hold on;
limits = data_limits( ...
    tv.WorkbookReferenceEIRP_dBW, tv.RequiredEIRP_dBW);
plot(limits, limits, "k--", LineWidth=1.2);
axis equal;
xlim(limits);
ylim(limits);
grid on;
colorbar;
xlabel("Workbook TV EIRP reference (dBW)");
ylabel("Report-equation TV EIRP (dBW)");
title("Report-Equation Cross-Check Against Workbook EIRP");
apply_style(gca);
export_figure(figureHandle, outputDirectory, ...
    "workbook_eirp_crosscheck");

figureHandle = figure(Visible="off", Color="white", ...
    Position=[100 100 850 620]);
scatter(tv.Longitude_deg, tv.Latitude_deg, 18, ...
    tv.RequiredEIRP_dBW, "filled");
axis equal;
grid on;
colorbar;
xlabel("Longitude (deg)");
ylabel("Latitude (deg)");
title("Required TV EIRP Across the East Africa Grid");
apply_style(gca);
export_figure(figureHandle, outputDirectory, ...
    "required_tv_eirp_map");

countrySummary = groupsummary( ...
    tv, "Country", "max", "RequiredEIRP_dBW");
countrySummary = sortrows( ...
    countrySummary, "max_RequiredEIRP_dBW", "descend");
figureHandle = figure(Visible="off", Color="white", ...
    Position=[100 100 900 620]);
barh(categorical(countrySummary.Country), ...
    countrySummary.max_RequiredEIRP_dBW, FaceColor=[0.10 0.45 0.75]);
grid on;
xlabel("Maximum required TV EIRP (dBW)");
title("Worst-Point TV EIRP by Country");
xlim([50 62]);
apply_style(gca);
export_figure(figureHandle, outputDirectory, ...
    "country_maximum_eirp");

serviceSummary = groupsummary( ...
    dataset, ["ServiceID", "Service"], "mean", ...
    "RequiredTransponderEquivalent");
serviceSummary = sortrows(serviceSummary, "ServiceID");
figureHandle = figure(Visible="off", Color="white", ...
    Position=[100 100 760 560]);
serviceCategories = categorical( ...
    serviceSummary.Service, serviceSummary.Service, Ordinal=true);
bar(serviceCategories, ...
    serviceSummary.mean_RequiredTransponderEquivalent, ...
    FaceColor=[0.20 0.65 0.35]);
grid on;
ylabel("Equivalent 36 MHz transponders");
activeRequired = engineeringSummary.Value( ...
    engineeringSummary.Metric == "Active transponders required");
title(sprintf( ...
    "Service Resource Requirement (Total Active Transponders = %d)", ...
    round(activeRequired)));
apply_style(gca);
export_figure(figureHandle, outputDirectory, ...
    "service_transponder_requirement");

figureHandle = figure(Visible="off", Color="white", ...
    Position=[100 100 980 620]);
importance = predictorImportance(models.RequiredEIRP);
bar(importance, FaceColor=[0.75 0.35 0.15]);
grid on;
xticks(1:numel(importance));
xticklabels(models.PredictorNames);
xtickangle(45);
ylabel("Predictor importance");
title("Required EIRP Model Feature Importance");
apply_style(gca);
export_figure(figureHandle, outputDirectory, ...
    "required_eirp_feature_importance");
end

function limits = data_limits(x, y)
minimum = min([x; y], [], "omitnan");
maximum = max([x; y], [], "omitnan");
padding = max(0.2, 0.04 * (maximum - minimum));
limits = [minimum - padding, maximum + padding];
end

function apply_style(axesHandle)
axesHandle.FontName = "Times New Roman";
axesHandle.FontSize = 11;
axesHandle.LineWidth = 0.9;
end

function export_figure(figureHandle, outputDirectory, fileStem)
pngFile = fullfile(outputDirectory, fileStem + ".png");
figFile = fullfile(outputDirectory, fileStem + ".fig");
exportgraphics(figureHandle, pngFile, Resolution=220);
savefig(figureHandle, figFile);
close(figureHandle);
end
