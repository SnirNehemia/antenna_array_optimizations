function element_patterns = load_element_patterns(directory_path)
% LOAD_ELEMENT_PATTERNS  Load and parse all CST element files from a directory.
%
%   element_patterns = LOAD_ELEMENT_PATTERNS(directory_path)
%
%   Discovers the element files in the directory, sorts them by the element
%   index encoded in the filename (e.g. [1], [2], ...), and parses each one.
%   Two export formats are accepted, one per folder:
%       .txt : CST far-field ASCII export  -> parse_cst_file (original path)
%       .ffs : CST far-field source file   -> parse_ffs_file
%   A folder holding both is refused (which set is the array is ambiguous).
%   All elements must share the same (N_theta x N_phi) grid.
%
%   Every returned element also carries
%       element_index : the [N] number from its filename (the CST port number;
%                       may be non-contiguous, e.g. 1..4, 24..30)
%       file_format   : 'txt' | 'ffs'
%       field_units   : 'V/m' | 'sqrt_gain' (gain-unit .txt exports, whose
%                       partial-gain columns parse_cst_file roots)
%   and, for .ffs only, power_radiated_w / power_accepted_w /
%   power_stimulated_w / frequency_hz (see parse_ffs_file). For .txt these four
%   are NaN (the export does not state them).
%
%   Inputs:
%       directory_path : path to the folder of CST export files.
%
%   Outputs:
%       element_patterns : struct array (1 x N_elements), ascending by element index.
%
%   Ported from src/io/cst_parser.py:load_element_patterns (.txt path);
%   .ffs path added for the tuner S-parameter work (tuner_sparams_plan.md WP3).
%   Part of: Antenna Array Pattern Optimization Tool.

txt_listing = dir(fullfile(directory_path, '*.txt'));
ffs_listing = dir(fullfile(directory_path, '*.ffs'));
% [PORT] Python sorted(dir.glob('*.txt')) + dir() -> MATLAB dir() listing.

if ~isempty(txt_listing) && ~isempty(ffs_listing)
    error('load_element_patterns:MixedFormats', ...
        ['Directory %s holds both .txt (%d) and .ffs (%d) element files. ' ...
         'Keep one format per data folder.'], ...
        directory_path, numel(txt_listing), numel(ffs_listing));
end
if ~isempty(ffs_listing)
    listing     = ffs_listing;
    file_format = 'ffs';
elseif ~isempty(txt_listing)
    listing     = txt_listing;
    file_format = 'txt';
else
    error('load_element_patterns:NoFiles', ...
        'No .txt or .ffs element files found in directory: %s', directory_path);
end

% Sort by the element index extracted from each filename.
n_files   = numel(listing);
elem_idx  = zeros(n_files, 1);
for i = 1:n_files
    elem_idx(i) = extract_element_index(listing(i).name);
end
[elem_idx, order] = sort(elem_idx);
listing    = listing(order);

if strcmp(file_format, 'ffs')
    duplicated = unique(elem_idx(diff(elem_idx) == 0));
    if ~isempty(duplicated)
        error('load_element_patterns:DuplicateIndex', ...
            ['Directory %s has more than one .ffs file for element index %s ' ...
             '(e.g. a frequency sweep). Put one frequency per data folder.'], ...
            directory_path, strjoin(arrayfun(@num2str, duplicated(:).', 'UniformOutput', false), ', '));
    end
end

reference_shape = [];
reference_components = {};
element_patterns = struct([]);
for i = 1:n_files
    element_file = fullfile(listing(i).folder, listing(i).name);
    if strcmp(file_format, 'ffs')
        pattern = parse_ffs_file(element_file);
        pattern.field_units = 'V/m';     % E at the 1 m reference, as parse_cst_file's field exports
    else
        pattern = parse_cst_file(element_file);
        pattern.power_radiated_w   = NaN;
        pattern.power_accepted_w   = NaN;
        pattern.power_stimulated_w = NaN;
        pattern.frequency_hz       = NaN;
    end
    pattern.element_index = elem_idx(i);
    pattern.file_format   = file_format;

    grid_shape = size(pattern.E_abs);
    component_names = sort(fieldnames(pattern.components));
    if isempty(reference_shape)
        reference_shape = grid_shape;
        reference_components = component_names;
    elseif ~isequal(grid_shape, reference_shape)
        error('load_element_patterns:ShapeMismatch', ...
            ['Grid shape mismatch across elements: ''%s'' has shape [%s], ' ...
             'expected [%s]. All elements must share the same grid.'], ...
            listing(i).name, num2str(grid_shape), num2str(reference_shape));
    elseif ~isequal(component_names, reference_components)
        error('load_element_patterns:ComponentMismatch', ...
            ['Polarization component mismatch across elements: ''%s'' has ' ...
             'components {%s}, expected {%s}. All elements must share the ' ...
             'same set of polarization components.'], ...
            listing(i).name, strjoin(component_names, ', '), strjoin(reference_components, ', '));
    end

    if isempty(element_patterns)
        element_patterns = pattern;
    else
        element_patterns(i) = pattern;
    end
end

if strcmp(file_format, 'ffs')
    frequencies = [element_patterns.frequency_hz];
    if any(abs(frequencies - frequencies(1)) > 1e-9 * frequencies(1))
        error('load_element_patterns:FrequencyMismatch', ...
            'The .ffs files in %s are at different frequencies (%s Hz).', ...
            directory_path, mat2str(unique(frequencies)));
    end
end
end


function idx = extract_element_index(filename)
% Extract the [N] element index from a CST filename.
% Ported from src/io/cst_parser.py:_extract_element_index.
tok = regexp(filename, '\[(\d+)\]', 'tokens', 'once');
if isempty(tok)
    error('load_element_patterns:NoIndex', ...
        ['Could not extract element index from filename ''%s''. ' ...
         'Expected a pattern like ''[N]'' (e.g. ''[3]'').'], filename);
end
idx = str2double(tok{1});
end
