function report_path = build_cw_report(json_path, template_path, report_path)
% ══════════════════════════════════════════════════════════════════
% BUILD_CW_REPORT
% Pour the CW EVM study's numbers into the HTML report.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   report_path = BUILD_CW_REPORT(json_path, template_path, report_path)
%
%   The report is one self-contained HTML file: its charts are drawn in the
%   browser from the study's JSON, which is inlined here in place of the
%   template's placeholder. Re-run run_cw_evm_study, then this, and the
%   tables and charts follow. (The prose in the template quotes headline
%   numbers by hand -- re-read it after any change to the study.)
%
%   Inputs:
%       json_path     : results/cw_evm_study.json from run_cw_evm_study.
%       template_path : the HTML template with a single '/*__STUDY_JSON__*/'.
%       report_path   : where to write the finished report.
%
%   Outputs:
%       report_path : as given.

PLACEHOLDER = '/*__STUDY_JSON__*/';

study_json = fileread(json_path);
template   = fileread(template_path);
if numel(strfind(template, PLACEHOLDER)) ~= 1
    error('build_cw_report:Placeholder', ...
        'The template must contain %s exactly once: %s', PLACEHOLDER, template_path);
end

% '</' inside a <script> would end it early; JSON never needs it unescaped.
study_json = strrep(study_json, '</', '<\/');
report = strrep(template, PLACEHOLDER, study_json);

file_id = fopen(report_path, 'w', 'n', 'UTF-8');
fprintf(file_id, '%s', report);
fclose(file_id);
end
