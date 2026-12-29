$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$csc="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
[void][IO.Directory]::CreateDirectory("$root\bin")
Push-Location -LiteralPath $root
try{
function Invoke-CompileGuard {
    & $csc /nologo /platform:x64 /optimize+ /warn:4 /warnaserror+ /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Management.dll @args
    if($LASTEXITCODE -ne 0){throw "Compilation failed"}
}
Invoke-CompileGuard /target:exe /out:tests\Cases.exe tests\Cases.cs Policy.cs
& .\tests\Cases.exe
if($LASTEXITCODE -ne 0){throw 'Unit tests failed'}
Invoke-CompileGuard /target:winexe /out:tests\Fixture.exe tests\Fixture.cs
Invoke-CompileGuard /target:exe /main:Lifecycle /out:tests\Lifecycle.exe tests\Lifecycle.cs Session.cs Policy.cs Launcher.cs
& .\tests\Lifecycle.exe
if($LASTEXITCODE -ne 0){throw 'Lifecycle tests failed'}
Invoke-CompileGuard /target:exe /main:LogCheck /out:tests\LogCheck.exe tests\LogCheck.cs Session.cs Policy.cs Launcher.cs
& .\tests\LogCheck.exe
if($LASTEXITCODE -ne 0){throw 'Log storage failed'}
Invoke-CompileGuard /target:exe /main:WatchLoop /out:tests\WatchLoop.exe tests\WatchLoop.cs Session.cs Policy.cs Launcher.cs
& .\tests\WatchLoop.exe
if($LASTEXITCODE -ne 0){throw 'Watch loop failed'}
Invoke-CompileGuard /target:exe /main:Handoff /out:tests\Handoff.exe tests\Handoff.cs Session.cs Policy.cs Launcher.cs
& .\tests\Handoff.exe
if($LASTEXITCODE -ne 0){throw 'Handoff failed'}
Invoke-CompileGuard /target:winexe /main:Launcher /out:bin\BF1ExitGuard.exe Session.cs Policy.cs Launcher.cs
(Get-FileHash -LiteralPath .\bin\BF1ExitGuard.exe).Hash
}finally{Pop-Location}