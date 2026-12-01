function buildEdfmex()
%> @brief build edfmex.mex* from the patched source in this folder
%>
%> Generates the edf2mex.h wrapper header from the locally installed SR
%> Research EDF API and compiles edfmex.cpp. The resulting mex is written to
%> the parent folder (eyetracker/edfmex.&lt;mexext&gt;).
%>
%> Why this exists: the upstream edfmex copied the file name into a fixed
%> 200 byte stack buffer and told mxGetString the buffer was as long as the
%> input, so a path of ~100+ characters corrupted the stack and aborted MATLAB
%> with "*** stack smashing detected ***" instead of raising an error. The copy
%> here sizes the buffer to the input. Two build-time issues are also handled:
%> makeHeader's regexes choke on the quotes in the 5.1.607 doxygen comments (they
%> invent fields such as `coordinate`), so comments are stripped from a local
%> copy of edf_data.h; and IO events are kept out of FEVENT so the rebuild
%> behaves exactly like the previously shipped binary.
%>
%> Requires: a C++ mex compiler (mex -setup cpp), EyeLink SDK headers in
%> /usr/include/EyeLink, libedfapi in /usr/lib/x86_64-linux-gnu. If
%> loadlibrary cannot read the API version, set the EDFAPI_VERSION environment
%> variable to the string printed by edf_get_version(), e.g.
%>   export EDFAPI_VERSION="5.1.607.0 Linux   standalone Jul 15 2026"
%>
%> Copyright (C) 2007 Christopher K. Kovach — AGPLv3, see README.md

	here = fileparts(mfilename('fullpath'));
	hdrOut = fullfile(here,'headers');
	headersDir = '/usr/include/EyeLink';
	if exist(hdrOut,'dir') ~= 7; mkdir(hdrOut); end

	%> 1. keep the SDK headers but strip comments: makeHeader parses
	%> edf_data.h with regexes and the quotes inside doxygen comments
	%> (head's "gaze") turn into bogus struct fields
	hdrFiles = {'edf.h','edftypes.h','edf_data.h'};
	for i = 1:numel(hdrFiles)
		src = fullfile(headersDir,hdrFiles{i});
		if exist(src,'file') ~= 2
			error('buildEdfmex:noHeader','Cannot find %s', src);
		end
		txt = fileread(src);
		txt = regexprep(txt, '/\*.*?\*/', '', 'dotall');	%> block comments
		txt = regexprep(txt, '//[^\n]*', '');				%> line comments
		fid = fopen(fullfile(hdrOut,hdrFiles{i}),'w');
		fprintf(fid,'%s',txt);
		fclose(fid);
	end

	%> 2. makeHeader writes edf2mex.h (embedding the API version string the
	%> mex checks at run time) and then calls mex with the right flags
	old = pwd;
	cd(here);
	restore = onCleanup(@() cd(old));
	makeHeader(true,true);
	fprintf('Built %s\n', fullfile(fileparts(here),['edfmex.' mexext]));
end
