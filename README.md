# TraceVault

Herramienta en PowerShell para revisar en un equipo Windows el cifrado de volúmenes y los cambios en discos.

## Qué hace

- Muestra los volúmenes e identifica las particiones del sistema
- Revisa el estado de BitLocker y permite desbloquear unidades autorizadas
- Busca rastros de VeraCrypt y TrueCrypt
- Detecta particiones creadas o eliminadas y formateos
- Muestra el historial USB desde el Logon time
- Genera reportes en JSON, CSV y HTML con SHA256

## Ejecución

Requiere permisos de administrador.

**PowerShell**

```powershell
irm 'https://raw.githubusercontent.com/traceforensics/TraceVault/main/TraceVault.ps1' | iex
```

**CMD**

```bat
powershell -NoProfile -Command "irm 'https://raw.githubusercontent.com/traceforensics/TraceVault/main/TraceVault.ps1' | iex"
```
