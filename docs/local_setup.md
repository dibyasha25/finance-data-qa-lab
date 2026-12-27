# Local session setup (Windows PowerShell)

Run these in every new terminal, from the repo folder, before any dbt command.
The private key and profiles.yml live outside the repo; the key passphrase is never stored in a file.

```powershell
.\.venv\Scripts\Activate.ps1
$env:DBT_PROFILES_DIR = "<folder that holds your profiles.yml>"
$s = Read-Host "Key passphrase" -AsSecureString
$env:SNOWFLAKE_KEY_PASSPHRASE = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
$env:PYTHONWARNINGS = "ignore:DSA is deprecated:UserWarning"
dbt debug   # expect: All checks passed
```

| Line | Why |
| --- | --- |
| Activate the venv | Uses the project's dbt 1.12 and dbt-snowflake 1.12 |
| `DBT_PROFILES_DIR` | profiles.yml is kept outside the repo (see profiles.example.yml) |
| `Read-Host -AsSecureString` | The passphrase is typed without showing on screen and lives only in this session's memory |
| `SNOWFLAKE_KEY_PASSPHRASE` | profiles.yml reads it with env_var(), so it is never written to a file |
| `PYTHONWARNINGS` | Hides a harmless DSA deprecation warning from the Snowflake connector (it is not about your key; key-pair auth uses RSA) |

## Troubleshooting
| Message | Cause | Fix |
| --- | --- | --- |
| Incorrect password, could not decrypt key | Passphrase mistyped at Read-Host | Run the two passphrase lines again |
| dbt looks for profiles in C:\Users\<you>\.dbt | DBT_PROFILES_DIR not set in this terminal | Set it again |
| Invalid -W option ignored | PYTHONWARNINGS uses a class name Python can't load at startup | Filter on the message text, as above |
