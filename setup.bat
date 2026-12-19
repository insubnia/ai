:: Link this repo's claude/ config into the machine's global Claude settings (Windows).
:: Safe to re-run. Needs admin rights or Developer Mode for mklink.

@echo off
set AI=%~dp0
if "%AI:~-1%"=="\" set AI=%AI:~0,-1%
set SRC=%AI%\claude
set DST=%USERPROFILE%\.claude

pushd .

:: ~/.claude
md "%DST%"
cd /d "%DST%"
del /f CLAUDE.md
mklink "%DST%\CLAUDE.md" "%SRC%\CLAUDE.md"

:: ~/.claude/rules (whole directory; rmdir only removes an existing link or empty dir)
md "%SRC%\rules"
rmdir "%DST%\rules"
mklink /d "%DST%\rules" "%SRC%\rules"

:: ~/.claude/skills: link each skill individually
:: (the folder also holds Claude-managed content such as synced/ and .trash/)
md "%SRC%\skills"
md "%DST%\skills"
for /d %%S in ("%SRC%\skills\*") do (
    rmdir "%DST%\skills\%%~nxS"
    mklink /d "%DST%\skills\%%~nxS" "%%~fS"
)

popd
