# Building MacType on Windows

## Prerequisites

- Visual Studio 2022 or Build Tools 2022 with Desktop development with C++
- MSVC v143 x86/x64 tools, C++ ATL for v143 (x86 and x64), and a Windows 10 or 11 SDK
- Git for Windows and PowerShell 7 (`pwsh`)
- Access to GitHub on the first build

The build uses the Visual Studio Installer's `vswhere.exe` to locate MSBuild and the native toolchain. Run it from an ordinary PowerShell session at the repository root.

## Release builds

```powershell
pwsh -NoProfile -File .\build.ps1
```

The default builds Win32 followed by x64. Choose one of these commands for a single architecture or a full rebuild.

```powershell
pwsh -NoProfile -File .\build.ps1 -Platform Win32
pwsh -NoProfile -File .\build.ps1 -Platform x64
pwsh -NoProfile -File .\build.ps1 -Rebuild
```

| Platform | Output directory | Core | Command-line launcher | Runtime dependency |
| --- | --- | --- | --- | --- |
| Win32 | `Release\` | `MacType.dll` | `macloader.exe` | `easyhk32.dll` |
| x64 | `x64\Release\` | `MacType64.dll` | `macloader64.exe` | `easyhk64.dll` |

The build produces native binaries and debug symbols. It does not install or launch MacType. The tray application, tuner, profiles and installer are outside this build.

After the first successful build you can open `gdipp.sln` in Visual Studio and build the corresponding **Release** platform directly. Debug, Infinality, Trace, static EasyHook and Detours-based core configurations have separate dependency requirements.

## Dependency layout

[build.ps1](../build.ps1) pins each repository to a commit. It reuses existing checkouts in `deps\src` and stops if a checkout points to another commit. Move that checkout aside before retrying if you need to preserve local work. Generated libraries go into `deps\lib`. No persistent environment variables are required.

| Source | Use in the Release build |
| --- | --- |
| [FreeType fork](https://github.com/snowie2000/freetype) | Static library with the multithreaded runtime. The pinned source already includes `FT_Glyph_To_BitmapEx`. Do not apply `glyph_to_bitmapex.diff` again. |
| [IniParser fork](https://github.com/snowie2000/IniParser) | Static configuration parser |
| [EasyHook](https://github.com/EasyHook/EasyHook) | Native EasyHookDll project only. The core project copies the matching DLL into the output directory. |
| [Microsoft Detours](https://github.com/microsoft/Detours) | Static library for the launcher, built with NMake |
| [wow64ext fork](https://github.com/snowie2000/rewolf-wow64ext) | Static library for Win32 only |

For manual builds, `gdipp.vcxproj` respects existing `FREETYPE_PATH` and `INI_PARSER_PATH` overrides. The script explicitly selects the pinned sources. If Visual Studio and the script use different headers, check these two variables.
