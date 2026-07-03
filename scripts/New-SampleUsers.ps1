<#
.SYNOPSIS
    Generates a sample users.csv (FirstName,LastName,Department) for New-LabUsers.ps1.
    Scalable: pass -Count to change how many users are produced.
.EXAMPLE
    .\scripts\New-SampleUsers.ps1
.EXAMPLE
    .\scripts\New-SampleUsers.ps1 -Count 500 -OutPath .\users.csv
#>

param(
    [int]$Count   = 100,
    [string]$OutPath = ".\users.csv"
)

# Pools of sample values. @( ) is an array literal.
$FirstNames  = @("James","Mary","John","Patricia","Robert","Jennifer","Michael","Linda",
                 "William","Elizabeth","David","Barbara","Richard","Susan","Joseph","Jessica")
$LastNames   = @("Smith","Johnson","Williams","Brown","Jones","Garcia","Miller","Davis",
                 "Rodriguez","Martinez","Hernandez","Lopez","Gonzalez","Wilson","Anderson","Taylor")
$Departments = @("IT","HR","Finance","Sales","Engineering")

# 1..$Count is the range 1,2,...,N. For each number, emit one object.
# The property NAMES (FirstName/LastName/Department) become the CSV column headers.
# "$array | Get-Random" picks one random element from the pool.
1..$Count | ForEach-Object {
    [PSCustomObject]@{
        FirstName  = $FirstNames  | Get-Random
        LastName   = $LastNames   | Get-Random
        Department = $Departments | Get-Random
    }
} | Export-Csv -Path $OutPath -NoTypeInformation -Encoding UTF8

Write-Host "Generated $Count users -> $OutPath" -ForegroundColor Green

# Show the first 5 rows so you can eyeball the result.
Import-Csv $OutPath | Select-Object -First 5 | Format-Table
