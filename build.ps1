[CmdletBinding()]
param(
    [ValidateSet('Win32', 'x64')]
    [string[]]$Platform = @('Win32', 'x64'),
    [switch]$Rebuild
)

$ErrorActionPreference = 'Stop'
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (!(Test-Path -LiteralPath $vswhere)) { throw 'Visual Studio Installer (vswhere) was not found.' }
$vs = & $vswhere -latest -products * -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$vs) { throw 'Install Visual Studio 2022 with Desktop development with C++.' }
$msbuild = "$vs\MSBuild\Current\Bin\MSBuild.exe"
$deps = Join-Path $PSScriptRoot 'deps'
New-Item -ItemType Directory -Force -Path "$deps\src", "$deps\lib" | Out-Null

function Get-BuildSource($repo, $commit) {
    $dir = Join-Path "$deps\src" ($repo.Split('/')[-1])
    if (!(Test-Path -LiteralPath "$dir\.git")) {
        if (Test-Path -LiteralPath $dir) { throw "Expected a Git checkout at $dir" }
        git init -q $dir
        if ($LASTEXITCODE) { throw "Cannot initialize $dir" }
    }
    $head = git -C $dir rev-parse --verify --quiet HEAD
    if (!$head) {
        Write-Host "Fetching $repo at $commit"
        git -C $dir fetch --depth 1 "https://github.com/$repo.git" $commit
        if ($LASTEXITCODE) { throw "Cannot fetch $repo" }
        git -C $dir checkout --quiet --detach $commit
        if ($LASTEXITCODE) { throw "Cannot check out $commit" }
    } elseif ($head -ne $commit) {
        throw "Expected $commit in $dir. Move the existing checkout aside and retry."
    }
}

Get-BuildSource snowie2000/freetype ef771574d04721baf45a1b66bfb4692193603088
Get-BuildSource snowie2000/IniParser a457397ffa9d20e8df43e2c143c60da78c16c059
Get-BuildSource EasyHook/EasyHook 16f641c8e2197b01095f548c94dcbe696a816a05
Get-BuildSource microsoft/Detours 8ec477064c39a260fb6d9916c3e602168e63c0a4
if ($Platform -contains 'Win32') {
    Get-BuildSource snowie2000/rewolf-wow64ext 667359c7967249dd9d28d8f8cef65b60e7e2d963
}

$target = if ($Rebuild) { 'Rebuild' } else { 'Build' }
function Build-Dependency($project, $name, $config = 'Release', $options = @()) {
    Write-Host "Building $name ($arch)"
    & $msbuild "$deps\src\$project" /nologo /v:minimal "/t:$target" "/p:Platform=$arch" "/p:Configuration=$config" `
        /p:PlatformToolset=v143 /p:WindowsTargetPlatformVersion=10.0 "/p:TargetName=$name" `
        "/p:OutDir=$deps\lib/" "/p:IntDir=$deps\obj\$name/" @options
    if ($LASTEXITCODE) { throw "Build failed for $name ($arch)" }
}

foreach ($arch in $Platform) {
    $cpu, $bits, $suffix = if ($arch -eq 'Win32') { 'x86', '32', '' } else { 'x64', '64', '64' }
    Build-Dependency 'IniParser\IniParser\IniParser.vcxproj' "iniparser$suffix"
    if ($arch -eq 'Win32') {
        Build-Dependency 'rewolf-wow64ext\src\wow64ext.vcxproj' 'wow64ext'
    }
    Build-Dependency 'EasyHook\EasyHookDll\EasyHookDll.vcxproj' "easyhk$bits" 'netfx4-Release' @(
        "/p:SolutionDir=$deps\src\EasyHook/", '/p:PostBuildEventUseInBuild=false',
        '/p:BuildProjectReferences=false'
    )
    $savedCL = $env:CL
    try {
        $env:CL = "$savedCL /source-charset:utf-8".Trim()
        Build-Dependency 'freetype\builds\windows\vc2010\freetype.vcxproj' "freetype$suffix" 'Release Static'
    } finally {
        $env:CL = $savedCL
    }

    Push-Location "$deps\src\Detours\src"
    try {
        $flags = if ($Rebuild) { '/A' } else { '' }
        & cmd.exe /d /c "call `"$vs\VC\Auxiliary\Build\vcvarsall.bat`" $cpu && set COPYCMD=/Y&& nmake /nologo $flags"
        if ($LASTEXITCODE) { throw "Build failed for Detours ($arch)" }
        Copy-Item -LiteralPath "..\lib.$cpu\detours.lib" -Destination "$deps\lib\detours$suffix.lib"
    } finally { Pop-Location }

    & $msbuild "$PSScriptRoot\gdipp.sln" /nologo /v:minimal /m "/t:$target" /p:Configuration=Release "/p:Platform=$arch" `
        "/p:FREETYPE_PATH=$deps\src\freetype" "/p:INI_PARSER_PATH=$deps\src\IniParser"
    if ($LASTEXITCODE) { throw "Build failed for MacType ($arch)" }

    $out = if ($arch -eq 'Win32') { "$PSScriptRoot\Release" } else { "$PSScriptRoot\x64\Release" }
    foreach ($file in "MacType$suffix.dll", "macloader$suffix.exe", "easyhk$bits.dll") {
        if (!(Test-Path -LiteralPath "$out\$file" -PathType Leaf)) { throw "Missing $out\$file" }
    }
    Write-Host "$arch Release built in $out"
}
