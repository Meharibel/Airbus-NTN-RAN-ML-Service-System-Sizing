function source = load_airbus_sizing_workbook(workbookPath)
%LOAD_AIRBUS_SIZING_WORKBOOK Read the engineering workbook without edits.

coverageRaw = readcell( ...
    workbookPath, "Sheet", "Coverage Area", "Range", "A1:S8241");
coverageData = coverageRaw(3:end, :);

coverage = table();
coverage.Description = string(coverageData(:, 1));
coverage.Longitude_deg = to_numeric(coverageData(:, 2));
coverage.Latitude_deg = to_numeric(coverageData(:, 3));
coverage.Country = strtrim(string(coverageData(:, 4)));
coverage.Population = to_numeric(coverageData(:, 5));
coverage.Altitude_km = to_numeric(coverageData(:, 6));
coverage.Azimuth_deg = to_numeric(coverageData(:, 7));
coverage.Elevation_deg = to_numeric(coverageData(:, 8));
coverage.AngularSeparation_deg = to_numeric(coverageData(:, 9));
coverage.PathLength_km = to_numeric(coverageData(:, 10));
coverage.RainRate001 = to_numeric(coverageData(:, 11));
coverage.GasAtten_dB = to_numeric(coverageData(:, 12));
coverage.RainFade996_dB = to_numeric(coverageData(:, 13));
coverage.RainFade9972_dB = to_numeric(coverageData(:, 14));
coverage.RainFade998_dB = to_numeric(coverageData(:, 15));
coverage.CloudAtten_dB = to_numeric(coverageData(:, 16));
coverage.FreeSpaceLoss_dB = to_numeric(coverageData(:, 17));
coverage.WorkbookRequiredEIRP_dBW = to_numeric(coverageData(:, 19));

valid = isfinite(coverage.Latitude_deg) ...
    & isfinite(coverage.Longitude_deg) ...
    & isfinite(coverage.Elevation_deg) ...
    & isfinite(coverage.FreeSpaceLoss_dB) ...
    & strlength(coverage.Country) > 0;
coverage = coverage(valid, :);
coverage.LocationID = (1:height(coverage)).';

systemRaw = readcell( ...
    workbookPath, "Sheet", "System Data", "Range", "A1:J38");
clearSkyRaw = readcell( ...
    workbookPath, "Sheet", "Clear Sky requirements", "Range", "A1:S56");

systemData = struct();
systemData.OrbitalSlot_degE = numeric_cell(systemRaw, 4, 3);
systemData.NumCarriers = numeric_cell(systemRaw, 6, 3);
systemData.TransponderOBO_dB = numeric_cell(systemRaw, 7, 3);
systemData.TransponderCIM_dB = numeric_cell(systemRaw, 8, 3);
systemData.EIRPDensity_dBWPerMHz = numeric_cell(systemRaw, 9, 3);
systemData.DesignMargin_dB = numeric_cell(systemRaw, 10, 3);
systemData.Bandwidth_MHz = numeric_cell(systemRaw, 13, 3);
systemData.TransponderEIRP_dBW = numeric_cell(systemRaw, 14, 3);
systemData.RollOff = numeric_cell(systemRaw, 9, 9);
systemData.DownlinkFrequency_GHz = numeric_cell(systemRaw, 18, 6);
systemData.UplinkFrequency_GHz = numeric_cell(systemRaw, 18, 4);
systemData.UplinkCN_dB = numeric_cell(systemRaw, 23, 3);
systemData.UplinkCI_dB = numeric_cell(systemRaw, 24, 3);
systemData.DownlinkCI_dB = numeric_cell(systemRaw, 25, 3);
systemData.AtmosphericLoss_dB = numeric_cell(systemRaw, 27, 3);
systemData.PointingLoss_dB = numeric_cell(systemRaw, 28, 3);
systemData.PolarizationLoss_dB = numeric_cell(systemRaw, 29, 3);
systemData.Beamwidth_deg = numeric_cell(systemRaw, 32, 3);
systemData.ImplementationLoss_dB = numeric_cell(systemRaw, 36, 3);
systemData.AmplifierPower_W = numeric_cell(systemRaw, 37, 3);
systemData.WorkbookSaturatedEIRP_dBW = numeric_cell(systemRaw, 38, 3);

% Report values: 58 dBW peak EIRP and 99.9/99.8 percent uplink/downlink.
systemData.ReportPeakEIRP_dBW = 58;
systemData.DesignPeakEIRP_dBW = systemData.ReportPeakEIRP_dBW;
systemData.UplinkAvailability_percent = 99.9;
systemData.DownlinkTargetAvailability_percent = 99.8;
systemData.EndToEndTargetAvailability_percent = 99.7;

waveformRaw = readcell( ...
    workbookPath, "Sheet", "Waveform Data", "Range", "A1:I28");
rows = 4:size(waveformRaw, 1);
requiredEsNo = to_numeric(waveformRaw(rows, 4));
mcs = strtrim(string(waveformRaw(rows, 5)));
bitsPerSymbol = to_numeric(waveformRaw(rows, 6));
validWaveform = ~ismissing(mcs) & strlength(mcs) > 0 ...
    & isfinite(requiredEsNo) & isfinite(bitsPerSymbol);
waveform = table( ...
    requiredEsNo(validWaveform), mcs(validWaveform), ...
    bitsPerSymbol(validWaveform), ...
    'VariableNames', { ...
        'RequiredEsNo_dB', 'MCS', 'BitsPerSymbol'});
[~, order] = sort(waveform.RequiredEsNo_dB);
waveform = waveform(order, :);

services = ["TV"; "Telemedicine"; "E-Learning"];
aggregateDemand = [ ...
    numeric_cell(clearSkyRaw, 21, 4); ...
    numeric_cell(clearSkyRaw, 21, 5); ...
    numeric_cell(clearSkyRaw, 21, 6)];
rxGT = [ ...
    numeric_cell(clearSkyRaw, 7, 13); ...
    numeric_cell(clearSkyRaw, 7, 14); ...
    numeric_cell(clearSkyRaw, 7, 14)];
selectedMCS = [ ...
    clean_text(clearSkyRaw{16, 16}); ...
    clean_text(clearSkyRaw{33, 15}); ...
    clean_text(clearSkyRaw{33, 15})];
targetCountry = ["All"; "Ethiopia"; "Ethiopia"];

serviceData = table( ...
    services, aggregateDemand, rxGT, selectedMCS, targetCountry, ...
    'VariableNames', { ...
        'Service', 'AggregateDemand_Mbps', 'RxGT_dBK', ...
        'ReportSelectedMCS', 'TargetCountry'});

source = struct();
source.Coverage = coverage;
source.SystemData = systemData;
source.Waveform = waveform;
source.Services = serviceData;
source.WorkbookPath = string(workbookPath);
end

function value = numeric_cell(raw, row, column)
value = raw{row, column};
if isnumeric(value) && isscalar(value)
    value = double(value);
else
    value = str2double(string(value));
end
if ~isfinite(value)
    error("Expected a numeric workbook value at row %d, column %d.", ...
        row, column);
end
end

function value = clean_text(value)
value = strtrim(string(value));
if ismissing(value) || strlength(value) == 0
    error("Expected a text value in the workbook.");
end
end

function values = to_numeric(cells)
values = nan(numel(cells), 1);
for index = 1:numel(cells)
    value = cells{index};
    if isnumeric(value) && isscalar(value)
        values(index) = double(value);
    elseif isstring(value) || ischar(value)
        parsed = str2double(string(value));
        if isfinite(parsed)
            values(index) = parsed;
        end
    end
end
end
