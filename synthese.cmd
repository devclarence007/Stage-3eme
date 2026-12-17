@echo off
setlocal EnableExtensions EnableDelayedExpansion
rem
rem synthese.cmd - Synthèse des commandes système du projet Stage-3eme (Windows)
rem
rem Version : 1.0.0
rem
rem Changelog :
rem   1.0.0 - Version initiale : synthèse Processeur / Mémoire vive / Modules mémoire
rem
rem Liste fixe des commandes exécutées (toute modification de la liste implique
rem une nouvelle version du script) :
rem   [1] powershell -NoProfile -Command "Get-CimInstance Win32_Processor | Select-Object Name,Architecture,NumberOfCores,NumberOfLogicalProcessors,MaxClockSpeed | Format-List"
rem   [2] powershell -NoProfile -Command "Get-CimInstance Win32_OperatingSystem | Select-Object TotalVisibleMemorySize,FreePhysicalMemory | Format-List"
rem   [3] powershell -NoProfile -Command "Get-CimInstance Win32_PhysicalMemoryArray | Select-Object MaxCapacity,MaxCapacityEx | Format-List; '---'; Get-CimInstance Win32_PhysicalMemory | Select-Object DeviceLocator,Capacity,Speed,SMBIOSMemoryType | Format-List"
rem
rem Les commandes sont exécutées via PowerShell/CIM pour une sortie stable,
rem indépendamment de la langue du système lorsque possible.

set "VERSION=1.0.0"
for %%I in ("%~nx0") do set "SCRIPT_NOM=%%~I"

rem --- Liste fixe des commandes (une entrée par commande) ---------------------
set "CMD_COUNT=3"
set "CMD_LABEL_1=powershell Get-CimInstance Win32_Processor"
set "CMD_LABEL_2=powershell Get-CimInstance Win32_OperatingSystem"
set "CMD_LABEL_3=powershell Get-CimInstance Win32_PhysicalMemory(Array/Memory)"

set "NO_SUDO=0"
set "RAW=0"
set "ECHECS=0"

rem --- Page de codes (UTF-8 pour les accents) ---------------------------------
for /f "tokens=2 delims=:." %%A in ('chcp') do set "ORIG_CP=%%A"
set "ORIG_CP=%ORIG_CP: =%"
chcp 65001 >nul 2>&1

rem --- Couleurs (désactivées si NO_COLOR est défini) --------------------------
set "BOLD="
set "BLUE="
set "GREEN="
set "YELLOW="
set "RED="
set "RESET="
set "USE_COLOR=1"
if defined NO_COLOR set "USE_COLOR=0"
rem Active les couleurs ANSI sur Windows 10+ ; inoffensif si non supporté.
if "%USE_COLOR%"=="1" (
  for /f %%E in ('echo prompt $E ^| cmd') do set "ESC=%%E"
  set "BOLD=!ESC![1m"
  set "BLUE=!ESC![34m"
  set "GREEN=!ESC![32m"
  set "YELLOW=!ESC![33m"
  set "RED=!ESC![31m"
  set "RESET=!ESC![0m"
)

rem --- Analyse des arguments --------------------------------------------------
:parse_args
if "%~1"=="" goto :args_done
if /I "%~1"=="-h" goto :do_help
if /I "%~1"=="--help" goto :do_help
if /I "%~1"=="-V" goto :do_version
if /I "%~1"=="--version" goto :do_version
if /I "%~1"=="--no-sudo" (
  set "NO_SUDO=1"
  shift
  goto :parse_args
)
if /I "%~1"=="--raw" (
  set "RAW=1"
  shift
  goto :parse_args
)
>&2 echo %SCRIPT_NOM% : option inconnue : %~1
>&2 call :usage
call :cleanup
endlocal & exit /b 2

:do_help
call :usage
call :cleanup
endlocal & exit /b 0

:do_version
echo %SCRIPT_NOM% %VERSION%
call :cleanup
endlocal & exit /b 0

:args_done

rem --- Vérification de PowerShell ---------------------------------------------
where powershell >nul 2>&1
if errorlevel 1 (
  set "HAS_POWERSHELL=0"
) else (
  set "HAS_POWERSHELL=1"
)

rem --- Dossier temporaire -----------------------------------------------------
set "TMP_DIR=%TEMP%\synthese.%RANDOM%.%RANDOM%"
mkdir "%TMP_DIR%" >nul 2>&1
if not exist "%TMP_DIR%" (
  echo %SCRIPT_NOM% : impossible de creer le dossier temporaire>&2
  call :cleanup
  exit /b 1
)

rem --- Exécution des commandes ------------------------------------------------
for /L %%I in (1,1,%CMD_COUNT%) do call :run_cmd %%I

rem --- En-tête ----------------------------------------------------------------
echo %BOLD%============================================================%RESET%
echo %BOLD% Synthèse système – v%VERSION%%RESET%
echo  Hôte : %COMPUTERNAME%
for /f "usebackq delims=" %%D in (`powershell -NoProfile -Command "Get-Date -Format 'dd/MM/yyyy HH:mm:ss'" 2^>nul`) do set "NOW=%%D"
if not defined NOW set "NOW=%DATE% %TIME%"
echo  Date : %NOW%
echo %BOLD%============================================================%RESET%

echo.
echo %BOLD%Commandes exécutées%RESET%
for /L %%I in (1,1,%CMD_COUNT%) do (
  call :pad_label "%%I" "!CMD_LABEL_%%I!"
  echo   [%%I/%CMD_COUNT%] !PADDED! !STATUT_COULEUR_%%I!!STATUT_PREFIX_%%I!!STATUT_LIBELLE_%%I!%RESET%
)

rem --- Processeur -------------------------------------------------------------
if exist "%FICHIER_1%" (
  for %%S in ("%FICHIER_1%") do if %%~zS GTR 0 (
    call :section "Processeur"
    call :get_value "%FICHIER_1%" "Name" CPU_MODELE
    call :get_value "%FICHIER_1%" "Architecture" CPU_ARCH_RAW
    call :get_value "%FICHIER_1%" "NumberOfCores" CPU_COEURS
    call :get_value "%FICHIER_1%" "NumberOfLogicalProcessors" CPU_THREADS
    call :get_value "%FICHIER_1%" "MaxClockSpeed" CPU_FREQ

    set "CPU_ARCH=!CPU_ARCH_RAW!"
    if "!CPU_ARCH_RAW!"=="9" set "CPU_ARCH=x64"
    if "!CPU_ARCH_RAW!"=="0" set "CPU_ARCH=x86"
    if "!CPU_ARCH_RAW!"=="12" set "CPU_ARCH=ARM64"
    if "!CPU_ARCH_RAW!"=="5" set "CPU_ARCH=ARM"
    if "!CPU_ARCH_RAW!"=="6" set "CPU_ARCH=Itanium"

    if defined CPU_MODELE call :ligne "Modèle" "!CPU_MODELE!"
    if defined CPU_ARCH if not "!CPU_ARCH!"=="" call :ligne "Architecture" "!CPU_ARCH!"
    if defined CPU_COEURS if not "!CPU_COEURS!"=="" call :ligne "Cœurs physiques" "!CPU_COEURS!"
    if defined CPU_THREADS if not "!CPU_THREADS!"=="" call :ligne "Threads" "!CPU_THREADS!"
    if defined CPU_FREQ if not "!CPU_FREQ!"=="" call :ligne "Fréquence max" "!CPU_FREQ! MHz"
  )
)

rem --- Mémoire vive -----------------------------------------------------------
if exist "%FICHIER_2%" (
  for %%S in ("%FICHIER_2%") do if %%~zS GTR 0 (
    call :section "Mémoire vive"
    call :get_value "%FICHIER_2%" "TotalVisibleMemorySize" MEM_TOTAL_KB
    call :get_value "%FICHIER_2%" "FreePhysicalMemory" MEM_FREE_KB
    if defined MEM_TOTAL_KB (
      if not defined MEM_FREE_KB set "MEM_FREE_KB=0"
      for /f "usebackq delims=" %%M in (`powershell -NoProfile -Command "$t=[uint64]'!MEM_TOTAL_KB!'; $f=[uint64]'!MEM_FREE_KB!'; $u=$t-$f; function F([uint64]$k){ if($k -ge 1048576){ '{0:N1}' -f ($k/1048576) + ' Gi' } elseif($k -ge 1024){ '{0:N0}' -f ($k/1024) + ' Mi' } else { [string]$k + ' Ki' } }; Write-Output ((F $t)+'|'+(F $u)+'|'+(F $f))" 2^>nul`) do set "MEM_LINE=%%M"
      if defined MEM_LINE (
        for /f "tokens=1,2,3 delims=|" %%A in ("!MEM_LINE!") do (
          call :ligne "Total" "%%A"
          call :ligne "Utilisée" "%%B"
          call :ligne "Disponible" "%%C"
        )
      ) else (
        call :ligne "Info" "non détectée"
      )
    ) else (
      call :ligne "Info" "non détectée"
    )
  )
)

rem --- Modules mémoire --------------------------------------------------------
if exist "%FICHIER_3%" (
  for %%S in ("%FICHIER_3%") do if %%~zS GTR 0 (
    call :section "Modules mémoire"
    call :get_value "%FICHIER_3%" "MaxCapacityEx" MEM_MAX_EX
    call :get_value "%FICHIER_3%" "MaxCapacity" MEM_MAX
    set "MEM_MAX_VAL="
    set "MEM_MAX_IS_BYTES=0"
    if defined MEM_MAX_EX (
      if not "!MEM_MAX_EX!"=="0" (
        set "MEM_MAX_VAL=!MEM_MAX_EX!"
        set "MEM_MAX_IS_BYTES=1"
      )
    )
    if not defined MEM_MAX_VAL if defined MEM_MAX set "MEM_MAX_VAL=!MEM_MAX!"
    if defined MEM_MAX_VAL (
      for /f "usebackq delims=" %%M in (`powershell -NoProfile -Command "$v=[uint64]'!MEM_MAX_VAL!'; $isBytes=[int]'!MEM_MAX_IS_BYTES!'; $kb=if($isBytes -eq 1){ [uint64]($v/1KB) } else { $v }; if($kb -ge 1048576){ '{0:N0}' -f ($kb/1048576) + ' GiB' } elseif($kb -ge 1024){ '{0:N0}' -f ($kb/1024) + ' MiB' } else { ""$kb KiB"" }" 2^>nul`) do set "MEM_MAX_FMT=%%M"
      if defined MEM_MAX_FMT call :ligne "Capacité max" "!MEM_MAX_FMT!"
    )

    for /f "usebackq delims=" %%L in (`powershell -NoProfile -Command "$types=@{0='Unknown';1='Other';2='DRAM';20='DDR';21='DDR2';24='DDR3';26='DDR4';30='LPDDR4';34='DDR5';35='LPDDR5'}; $list=@(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue); if($list.Count -eq 0){ exit 0 }; foreach($m in $list){ $cap=[uint64]$m.Capacity; if($cap -ge 1073741824){ $cs=[string]([math]::Round($cap/1GB,0))+'Gi' } else { $cs=[string]([math]::Round($cap/1MB,0))+'Mi' }; $t=''; if($null -ne $m.SMBIOSMemoryType -and $types.ContainsKey([int]$m.SMBIOSMemoryType)){ $t=$types[[int]$m.SMBIOSMemoryType] } elseif($null -ne $m.SMBIOSMemoryType){ $t='Type '+[string]$m.SMBIOSMemoryType }; $spd=''; if($m.Speed){ $spd=[string]$m.Speed+' MHz' }; $loc=[string]$m.DeviceLocator; $details=$cs; if($t){ $details=$details+', '+$t }; if($spd){ $details=$details+', '+$spd }; Write-Output ($loc+'|'+$details) }" 2^>nul`) do (
      set "MOD_LINE=%%L"
      for /f "tokens=1,* delims=|" %%A in ("!MOD_LINE!") do (
        set "MOD_LOC=%%A"
        set "MOD_DET=%%B"
        if defined MOD_LOC if not "!MOD_LOC!"=="" call :ligne "!MOD_LOC!" "!MOD_DET!"
      )
    )
  )
)

rem --- Sorties brutes (--raw) -------------------------------------------------
if "%RAW%"=="1" (
  call :section "Sorties brutes"
  for /L %%I in (1,1,%CMD_COUNT%) do (
    echo %BOLD%--- !CMD_LABEL_%%I! ---%RESET%
    if exist "!FICHIER_%%I!" (
      for %%S in ("!FICHIER_%%I!") do if %%~zS GTR 0 (
        type "!FICHIER_%%I!"
      ) else (
        echo (aucune sortie^)
      )
    ) else (
      echo (aucune sortie^)
    )
    echo.
  )
)

rem --- Bilan ------------------------------------------------------------------
echo.
if "%ECHECS%"=="0" (
  echo %GREEN%Synthèse terminée : toutes les commandes disponibles ont été exécutées.%RESET%
  set "EXIT_CODE=0"
) else (
  echo %RED%Synthèse terminée avec %ECHECS% commande(s^) en échec.%RESET%
  set "EXIT_CODE=1"
)
if defined TMP_DIR if exist "%TMP_DIR%" rd /s /q "%TMP_DIR%" >nul 2>&1
if defined ORIG_CP chcp %ORIG_CP% >nul 2>&1
endlocal & exit /b %EXIT_CODE%

rem === Sous-routines ==========================================================

:run_cmd
set "IDX=%~1"
set "FICHIER_%IDX%=%TMP_DIR%\%IDX%.txt"
set "CODE_%IDX%=0"

if "%HAS_POWERSHELL%"=="0" (
  set "CODE_%IDX%=5"
  goto :run_cmd_status
)

set "OUTFILE=!FICHIER_%IDX%!"
call :cmd_%IDX%
set "CODE_%IDX%=!ERRORLEVEL!"

:run_cmd_status
if "!CODE_%IDX%!"=="0" (
  set "STATUT_LIBELLE_%IDX%=OK"
  set "STATUT_COULEUR_%IDX%=%GREEN%"
  set "STATUT_PREFIX_%IDX%=✔ "
) else if "!CODE_%IDX%!"=="5" (
  set "STATUT_LIBELLE_%IDX%=non disponible (commande absente)"
  set "STATUT_COULEUR_%IDX%=%YELLOW%"
  set "STATUT_PREFIX_%IDX%=– "
) else if "!CODE_%IDX%!"=="127" (
  set "STATUT_LIBELLE_%IDX%=non disponible (commande absente)"
  set "STATUT_COULEUR_%IDX%=%YELLOW%"
  set "STATUT_PREFIX_%IDX%=– "
) else (
  set "STATUT_LIBELLE_%IDX%=ECHEC (code !CODE_%IDX%!)"
  set "STATUT_COULEUR_%IDX%=%RED%"
  set "STATUT_PREFIX_%IDX%=✘ "
  set /a ECHECS+=1
)
goto :eof

:cmd_1
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; Get-CimInstance Win32_Processor | Select-Object Name,Architecture,NumberOfCores,NumberOfLogicalProcessors,MaxClockSpeed | Format-List" >"%OUTFILE%" 2>&1
goto :eof

:cmd_2
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; Get-CimInstance Win32_OperatingSystem | Select-Object TotalVisibleMemorySize,FreePhysicalMemory | Format-List" >"%OUTFILE%" 2>&1
goto :eof

:cmd_3
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; Get-CimInstance Win32_PhysicalMemoryArray | Select-Object MaxCapacity,MaxCapacityEx | Format-List; Write-Output '---'; Get-CimInstance Win32_PhysicalMemory | Select-Object DeviceLocator,Capacity,Speed,SMBIOSMemoryType | Format-List" >"%OUTFILE%" 2>&1
goto :eof


:usage
echo Usage : %SCRIPT_NOM% [OPTIONS]
echo.
echo Exécute les commandes système du projet et affiche une synthèse dans le terminal.
echo.
echo Options :
echo   -h, --help     Affiche cette aide et quitte
echo   -V, --version  Affiche la version du script et quitte
echo   --no-sudo      Accepté pour parité CLI (sans effet sous Windows)
echo   --raw          Affiche aussi les sorties complètes des commandes
echo.
echo Commandes exécutées :
echo   - %CMD_LABEL_1%
echo   - %CMD_LABEL_2%
echo   - %CMD_LABEL_3%
echo.
echo Version : %VERSION%
goto :eof

:section
echo.
echo %BOLD%%BLUE%── %~1 ──%RESET%
goto :eof

:ligne
set "LIB=%~1"
set "VAL=%~2"
set "PAD=                 "
set "LIBPAD=!LIB!%PAD%"
set "LIBPAD=!LIBPAD:~0,17!"
echo   !LIBPAD!: !VAL!
goto :eof

:pad_label
set "PADDED=%~2                              "
set "PADDED=!PADDED:~0,44!"
goto :eof

:get_value
rem %1=fichier %2=clé %3=nom_variable_resultat
set "%~3="
for /f "usebackq tokens=1,* delims=:" %%A in (`findstr /B /C:"%~2 " "%~1" 2^>nul`) do (
  if not defined %~3 (
    set "_VAL=%%B"
    if defined _VAL set "_VAL=!_VAL:~1!"
    set "%~3=!_VAL!"
  )
)
set "_VAL="
goto :eof

:cleanup
if defined TMP_DIR if exist "%TMP_DIR%" rd /s /q "%TMP_DIR%" >nul 2>&1
if defined ORIG_CP chcp %ORIG_CP% >nul 2>&1
goto :eof
