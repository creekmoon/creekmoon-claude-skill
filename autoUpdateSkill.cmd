@echo off
setlocal EnableDelayedExpansion

title Creekmoon Skill Installer

cls
echo.
echo  ================================================================
echo    Creekmoon Claude Skill Installer
echo  ================================================================

set TMPF=%TEMP%\csk_%RANDOM%.tmp
set "SKCOUNT=0"
set "GITOK=N"
set "REPO_READY=N"
set "REPO="
set "API_URL=https://gitee.com/api/v5/repos/creekmoon/creekmoon-claude-skill/contents"

:: ----------------------------------------------------------------
:: Alias map: when a skill directory is renamed, add a pair here.
:: ALIAS_OLD_n  = the old directory name (to be cleaned up)
:: ALIAS_NEW_n  = the new directory name (the one in the repo now)
:: Newest aliases first so version checks prefer the latest old copy.
:: ----------------------------------------------------------------
set "ALIAS_COUNT=6"
set "ALIAS_OLD_1=creekmoon-trailblazer-readme"
set "ALIAS_NEW_1=creekmoon-readme"
set "ALIAS_OLD_2=creekmoon-lightcone-readme"
set "ALIAS_NEW_2=creekmoon-readme"
set "ALIAS_OLD_3=creekmoon-aglaea-design"
set "ALIAS_NEW_3=creekmoon-design"
set "ALIAS_OLD_4=creekmoon-cerydra-codex"
set "ALIAS_NEW_4=creekmoon-codex"
set "ALIAS_OLD_5=creekmoon-topaz-pm"
set "ALIAS_NEW_5=creekmoon-pm"
set "ALIAS_OLD_6=n8n-artist"
set "ALIAS_NEW_6=creekmoon-n8n-artist"

:: ----------------------------------------------------------------
:: Removed skills: deleted from the repo; clean up local copies on update
:: ----------------------------------------------------------------
set "REMOVED_COUNT=2"
set "REMOVED_1=creekmoon-fuxuan-testcase"
set "REMOVED_2=creekmoon-strategic-decision-report"

:: ================================================================
:: STEP 0 - Connectivity
:: ================================================================
echo.
echo  [ Step 0 ]  Testing connectivity...
echo.

curl -s --max-time 8 "https://gitee.com/creekmoon/creekmoon-claude-skill/raw/master/README.md" -o nul 2>nul
if not errorlevel 1 (
    set "RAW=https://gitee.com/creekmoon/creekmoon-claude-skill/raw/master"
    set "GIT_URL=https://gitee.com/creekmoon/creekmoon-claude-skill.git"
    echo          [OK]  Gitee
    git --version >nul 2>nul
    if not errorlevel 1 set "GITOK=Y"
    goto :STEP1
)

echo.
echo          [ERROR]  Cannot reach Gitee. Check your network.
pause & exit /b 1

:: ================================================================
:: STEP 1 - Install location
:: ================================================================
:STEP1
echo.
echo  ----------------------------------------------------------------
echo  [ Step 1 ]  Choose install location
echo.
echo          [1]  Global   -^>  %USERPROFILE%\.claude\skills
echo          [2]  Current  -^>  %CD%\.claude\skills
echo.

:PICK_LOC
choice /c 12 /n /m "         Enter choice (1/2): "
if errorlevel 2 (
    set "TDIR=%CD%\.claude\skills"
    goto :STEP2
)
if errorlevel 1 (
    set "TDIR=%USERPROFILE%\.claude\skills"
    goto :STEP2
)

:: ================================================================
:: STEP 2 - List skills with version comparison
:: ================================================================
:STEP2
echo.
echo          Install to: %TDIR%
echo.
echo  ----------------------------------------------------------------
echo  [ Step 2 ]  Discovering skills and versions (please wait)...
echo.

call :LOAD_SKILLS
if "%SKCOUNT%"=="0" (
    echo          [ERROR]  No skills found from remote source.
    goto :END
)

for /l %%i in (1,1,%SKCOUNT%) do (
    set "RV%%i=N/A"
    set "LV%%i=---"
    call :FETCH_REMOTE_VER %%i
    call :FETCH_LOCAL_VER %%i
)

echo.
echo  #    Skill Name                               Remote       Installed    Status
echo  ---- ---------------------------------------- ------------ ------------ --------
for /l %%i in (1,1,%SKCOUNT%) do (
    set "ST=[new   ]"
    if "!LMIG%%i!"=="Y" (
        set "ST=[migrate]"
    ) else (
        if "!LV%%i!"=="!RV%%i!"  set "ST=[ok    ]"
        if not "!LV%%i!"=="---" (
            if not "!LV%%i!"=="!RV%%i!"  set "ST=[update]"
        )
    )
    set "_N=!SK%%i!                                        "
    set "_N=!_N:~0,40!"
    set "_R=!RV%%i!            "
    set "_R=!_R:~0,12!"
    set "_L=!LV%%i!            "
    set "_L=!_L:~0,12!"
    echo  [%%i]  !_N! !_R! !_L! !ST!
)

echo.
echo  ----------------------------------------------------------------
echo.
echo          Numbers (comma-separated) ^| A = all ^| Q = quit
echo          Example:  1,3,5   or   A
echo.

:PICK_SKILLS
set "INP="
set /p INP=         ^>^> 
if not defined INP goto :PICK_SKILLS
if /i "!INP!"=="Q" goto :END

for /l %%i in (1,1,%SKCOUNT%) do set "SEL%%i=N"

if /i "!INP!"=="A" (
    for /l %%i in (1,1,%SKCOUNT%) do set "SEL%%i=Y"
    goto :STEP3
)

:: Parse comma-separated numbers
set "_P=!INP:,= !"
for %%n in (!_P!) do (
    for /l %%i in (1,1,%SKCOUNT%) do (
        if "%%n"=="%%i" set "SEL%%i=Y"
    )
)

:: ================================================================
:: STEP 3 - Download and install
:: ================================================================
:STEP3
set "ANY=N"
for /l %%i in (1,1,%SKCOUNT%) do if "!SEL%%i!"=="Y" set "ANY=Y"
if "!ANY!"=="N" (
    echo.
    echo          Nothing selected. Exiting.
    goto :END
)

:: Guard: TDIR must be defined before any install operation
if not defined TDIR (
    echo.
    echo          [ERROR]  Install path not set. Aborting.
    goto :END
)

echo.
echo  ----------------------------------------------------------------
echo  [ Step 3 ]  Installing...
echo.
echo          Will install:
for /l %%i in (1,1,%SKCOUNT%) do (
    if "!SEL%%i!"=="Y" echo              - !SK%%i!
)
echo.

if "!GITOK!"=="Y" (
    if "!REPO_READY!"=="Y" (
        call :INSTALL_FROM_REPO
        goto :DONE
    )
    set "REPO=%TEMP%\csk_%RANDOM%"
    echo          Cloning repository...
    git clone --depth 1 "!GIT_URL!" "!REPO!" 2>nul
    if not errorlevel 1 (
        set "REPO_READY=Y"
        call :INSTALL_FROM_REPO
        goto :DONE
    )
    if exist "!REPO!" rd /s /q "!REPO!" 2>nul
    set "REPO="
    echo          git clone failed, falling back to HTTP...
    echo.
)

:: HTTP fallback: recursively stage the complete skill, then mirror it into place
echo          Downloading via HTTP (complete skill)...
if not exist "%TDIR%" mkdir "%TDIR%"
for /l %%i in (1,1,%SKCOUNT%) do (
    if "!SEL%%i!"=="Y" (
        call :INSTALL_FROM_HTTP "!SK%%i!"
        if not errorlevel 1 (
            echo          [OK]   !SK%%i!
            call :REMOVE_ALIAS "!SK%%i!"
        ) else (
            echo          [FAIL] !SK%%i!
        )
    )
)

:DONE
call :REMOVE_DELETED_SKILLS
echo.
echo  ================================================================
echo    Done!  Installed to:
echo    %TDIR%
echo  ================================================================

:END
if defined REPO if exist "%REPO%" rd /s /q "%REPO%" 2>nul
if exist "%TMPF%" del "%TMPF%" 2>nul
echo.
pause
exit /b 0

:: ================================================================
:: Subroutines
:: ================================================================

:LOAD_SKILLS
set "SKCOUNT=0"
if "!GITOK!"=="Y" (
    set "REPO=%TEMP%\csk_%RANDOM%"
    git clone --depth 1 "!GIT_URL!" "!REPO!" >nul 2>nul
    if not errorlevel 1 (
        set "REPO_READY=Y"
        for /f "delims=" %%d in ('dir /b /ad /on "!REPO!" 2^>nul') do (
            if exist "!REPO!\%%d\SKILL.md" call :ADD_SKILL "%%d"
        )
    ) else (
        if exist "!REPO!" rd /s /q "!REPO!" 2>nul
        set "REPO="
    )
)
if "!SKCOUNT!"=="0" call :LOAD_SKILLS_HTTP
goto :EOF

:LOAD_SKILLS_HTTP
for /f "usebackq delims=" %%d in (`powershell -NoProfile -Command "$ErrorActionPreference='Stop'; $items = Invoke-RestMethod '%API_URL%'; $items | Where-Object { $_.type -eq 'dir' } | Sort-Object name | ForEach-Object { $_.name }" 2^>nul`) do (
    curl -fsSL "!RAW!/%%d/SKILL.md" -o nul 2>nul
    if not errorlevel 1 call :ADD_SKILL "%%d"
)
goto :EOF

:ADD_SKILL
set /a SKCOUNT+=1
set "SK!SKCOUNT!=%~1"
goto :EOF

:INSTALL_FROM_REPO
if not exist "%TDIR%" mkdir "%TDIR%"
for /l %%i in (1,1,%SKCOUNT%) do (
    if "!SEL%%i!"=="Y" (
        set "_SRC=!REPO!\!SK%%i!"
        set "_DST=%TDIR%\!SK%%i!"
        :: Verify source anchor file exists before mirroring (prevent empty-source wipe)
        if exist "!_SRC!\SKILL.md" (
            robocopy "!_SRC!" "!_DST!" /MIR /NFL /NDL /NJH /NJS >nul 2>nul
            echo          [OK]   !SK%%i!
            call :REMOVE_ALIAS "!SK%%i!"
        ) else (
            echo          [SKIP] !SK%%i!  (source incomplete, skipped)
        )
    )
)
goto :EOF

:INSTALL_FROM_HTTP
:: %~1 = skill name; keep the existing install untouched until staging succeeds
set "_HTTP_STAGE=%TEMP%\csk_http_%RANDOM%_%RANDOM%"
set "CSK_API=%API_URL%"
set "CSK_SKILL=%~1"
set "CSK_STAGE=!_HTTP_STAGE!"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ProgressPreference='SilentlyContinue'; $ErrorActionPreference='Stop'; function Sync-RemoteDir([string]$RelativePath, [string]$LocalPath) { $items = Invoke-RestMethod -Uri ($env:CSK_API + '/' + $RelativePath) -TimeoutSec 20; New-Item -ItemType Directory -Force -Path $LocalPath | Out-Null; foreach ($item in $items) { if ($item.type -eq 'dir') { Sync-RemoteDir $item.path (Join-Path $LocalPath $item.name) } elseif ($item.type -eq 'file') { Invoke-WebRequest -UseBasicParsing -Uri $item.download_url -OutFile (Join-Path $LocalPath $item.name) -TimeoutSec 30 } } }; Sync-RemoteDir $env:CSK_SKILL $env:CSK_STAGE" >nul
if errorlevel 1 (
    if exist "!_HTTP_STAGE!" rd /s /q "!_HTTP_STAGE!" 2>nul
    exit /b 1
)
if not exist "!_HTTP_STAGE!\SKILL.md" (
    if exist "!_HTTP_STAGE!" rd /s /q "!_HTTP_STAGE!" 2>nul
    exit /b 1
)
set "_HTTP_DST=%TDIR%\%~1"
robocopy "!_HTTP_STAGE!" "!_HTTP_DST!" /MIR /NFL /NDL /NJH /NJS >nul 2>nul
set "_HTTP_RC=!ERRORLEVEL!"
if exist "!_HTTP_STAGE!" rd /s /q "!_HTTP_STAGE!" 2>nul
if !_HTTP_RC! GEQ 8 exit /b 1
exit /b 0

:REMOVE_ALIAS
:: %~1 = new skill name just installed; remove old alias dir if present
for /l %%a in (1,1,%ALIAS_COUNT%) do (
    if /i "%~1"=="!ALIAS_NEW_%%a!" (
        if exist "%TDIR%\!ALIAS_OLD_%%a!" (
            rd /s /q "%TDIR%\!ALIAS_OLD_%%a!" 2>nul
            if exist "%TDIR%\!ALIAS_OLD_%%a!" (
                echo          [WARN] Failed to remove old directory: !ALIAS_OLD_%%a!
            ) else (
                echo          [MIGRATED] Removed old directory: !ALIAS_OLD_%%a!
            )
        )
    )
)
goto :EOF

:REMOVE_DELETED_SKILLS
:: Clean up local copies of skills that have been removed from the repository
for /l %%a in (1,1,%REMOVED_COUNT%) do (
    if exist "%TDIR%\!REMOVED_%%a!" (
        rd /s /q "%TDIR%\!REMOVED_%%a!" 2>nul
        if exist "%TDIR%\!REMOVED_%%a!" (
            echo          [WARN] Failed to remove obsolete skill: !REMOVED_%%a!
        ) else (
            echo          [REMOVED] Deleted obsolete skill: !REMOVED_%%a!
        )
    )
)
goto :EOF

:FETCH_REMOTE_VER
:: When repo already cloned, read version from local clone — avoids redundant HTTP per skill
if "!REPO_READY!"=="Y" (
    for %%s in (!SK%~1!) do (
        if exist "!REPO!\%%s\SKILL.md" (
            copy /y "!REPO!\%%s\SKILL.md" "%TMPF%" >nul 2>nul
            for /f "tokens=2 delims=: " %%v in ('findstr /b /i "version:" "%TMPF%" 2^>nul') do set "RV%~1=%%v"
            del "%TMPF%" 2>nul
        )
    )
    goto :EOF
)
:: Fallback: HTTP fetch (used when git clone was unavailable)
curl -sL --max-time 10 "%RAW%/!SK%~1!/SKILL.md" -o "%TMPF%" 2>nul
if exist "%TMPF%" (
    for /f "tokens=2 delims=: " %%v in ('findstr /b /i "version:" "%TMPF%" 2^>nul') do set "RV%~1=%%v"
    del "%TMPF%" 2>nul
)
goto :EOF

:FETCH_LOCAL_VER
:: Check local installed version into LV%1
:: Copies local file to %TMPF% to avoid delayed expansion in FOR /f
for %%s in (!SK%~1!) do (
    if exist "%TDIR%\%%s\SKILL.md" (
        copy /y "%TDIR%\%%s\SKILL.md" "%TMPF%" >nul 2>nul
        for /f "tokens=2 delims=: " %%v in ('findstr /b /i "version:" "%TMPF%" 2^>nul') do set "LV%~1=%%v"
        del "%TMPF%" 2>nul
    )
)
:: Alias fallback: if skill was renamed, flag LMIG so it shows as [migrate]
if "!LV%~1!"=="---" (
    for %%s in (!SK%~1!) do (
        for /l %%a in (1,1,%ALIAS_COUNT%) do (
            if "!LV%~1!"=="---" (
                if /i "%%s"=="!ALIAS_NEW_%%a!" (
                    if exist "%TDIR%\!ALIAS_OLD_%%a!\SKILL.md" (
                        set "LMIG%~1=Y"
                        copy /y "%TDIR%\!ALIAS_OLD_%%a!\SKILL.md" "%TMPF%" >nul 2>nul
                        for /f "tokens=2 delims=: " %%v in ('findstr /b /i "version:" "%TMPF%" 2^>nul') do set "LV%~1=%%v"
                        del "%TMPF%" 2>nul
                    )
                )
            )
        )
    )
)
goto :EOF
