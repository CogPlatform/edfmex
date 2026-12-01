# edfmex source (patched)

`edfmex.cpp` / `edfmex.h` / `makeHeader.m` are a copy of
[UT-VisionMotionDecision/edfmex](https://github.com/UT-VisionMotionDecision/edfmex)
(Christopher K. Kovach, **AGPLv3** — the copyright header is kept in each file),
patched so the mex can be rebuilt and no longer aborts MATLAB on long file
names. `buildEdfmex.m` is new and does the build.

## Why

The shipped `edfmex.mexa64` copies the name it is given into a **fixed 200 byte
stack buffer** while telling `mxGetString` that the buffer is as long as the
input:

```cpp
char FileName[200];
chk = mxGetString(prhs[0], FileName, mxGetNumberOfElements(prhs[0])+1);
```

Any path of roughly 100+ characters therefore writes past the buffer. glibc's
stack protector kills the process — MATLAB dies with

```
*** stack smashing detected ***: terminated
```

instead of raising an error. ALF session paths from `runExperiment` hit this
routinely (`…/2026-11-06/001/eyetracking.raw.eyelink.2026-11-06-17-13-20_001_guoxr.edf`
is 127 characters), and a crash takes the whole analysis session with it.

The fix sizes the buffer to the input:

```cpp
mwSize nameLen = mxGetNumberOfElements(prhs[0]) + 1;
std::vector<char> nameBuf(nameLen);
char * FileName = nameBuf.data();
chk = mxGetString(prhs[0], FileName, nameLen);
```

`<cstring>` was also added to `edfmex.cpp` (`strcmp`/`memcpy` in the generated
header are no longer pulled in transitively by g++ 15).

## Build-time patches in `makeHeader.m`

1. **Linux branch** — upstream only had macOS/Windows paths and called
   `error('Please add the default paths for unix...')`. It now points at
   `/usr/include/EyeLink` and `/usr/lib/x86_64-linux-gnu`.
2. **`loadlibrary` path** — the SDK installs `libedfapi.so`, not `edfapi.so`,
   so the full file name is passed. Setting the `EDFAPI_VERSION` environment
   variable skips `loadlibrary` (deprecated) and supplies the version string the
   mex compares against at run time.
3. **IO events stay out of `FEVENT`** — upstream appends button/input events to
   both `FEVENT` and `IOEVENT`, which adds ~100 records with no gaze data to
   `FEVENT` and shifts every index. The rebuild matches the previously shipped
   binary: IO events in `IOEVENT` only.

`buildEdfmex.m` additionally copies the SDK headers into `headers/` with the C
comments stripped: `makeHeader` parses `edf_data.h` with regular expressions, and
the quotes in the 5.1.607 doxygen comments (`head's "gaze"`) make it invent
fields such as `coordinate`, which then fail to compile.

## Build

```matlab
cd ~/Code/edfmex/source
addpath(pwd);
buildEdfmex;      %> writes ../edfmex.<mexext>, i.e. ~/Code/edfmex/edfmex.mexa64
```

Then copy the result into Opticka:

```bash
cp ~/Code/edfmex/edfmex.mexa64 ~/Code/opticka/eyetracker/edfmex.mexa64
```

Requirements: `mex -setup cpp` configured (g++ works), EyeLink SDK headers in
`/usr/include/EyeLink`, `libedfapi` in `/usr/lib/x86_64-linux-gnu`. The `headers/`
and `edf2mex.h` build artefacts are generated, not tracked.

If the version lookup fails, set the environment variable before building:

```bash
export EDFAPI_VERSION="5.1.607.0 Linux   standalone Jul 15 2026"
```

`getEdfApiVersion` tries, in order: `EDFAPI_VERSION`, `loadlibrary` (with an
alias — without one the library is registered as `libedfapi` and `calllib` with
`edfapi` fails with *Library was not found*), the version banner embedded in the
shared library, and finally `edf2asc`'s banner. `makeHeader` closes its functions
implicitly, so do not add a trailing `end` to a helper in that file.

## Verification after rebuilding

Against a 500 Hz EyeLink II file, the rebuilt mex returns the same `FSAMPLE`
arrays, the same 888 `FEVENT` entries (identical type histogram and
`codestring`s) and the same 48 `RECORDINGS` as the previously shipped binary.
The only difference is `FSAMPLE.hdata` (raw head-tracker bytes), which Opticka
never reads. Paths of 115, 127 and 151 characters now load where the old binary
aborted the process.

