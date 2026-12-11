$AllureBinPath = "C:\luponos\1c-smoke-project\tools\allure\bin"
$NewPath = (([Environment]::GetEnvironmentVariable("PATH", "User") -split ";") | ?{ $_ -and $_ -notlike "*\allure-*\bin" }) -join ";"
[Environment]::SetEnvironmentVariable("PATH", "$NewPath;$AllureBinPath", "User")