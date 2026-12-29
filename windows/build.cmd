@echo off
setlocal
pushd "%~dp0"
dotnet restore DeadLine.csproj --locked-mode || goto :fail
dotnet publish DeadLine.csproj --no-restore -c Release -o "%~dp0out\DeadLine-Windows-x64" || goto :fail
echo Ready: out\DeadLine-Windows-x64\DeadLine.exe
popd
exit /b 0
:fail
popd
exit /b 1
