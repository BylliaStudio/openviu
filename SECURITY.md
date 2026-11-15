# Seguridad

## Cómo avisar de un fallo de seguridad

Si encuentras un problema de seguridad en Openviu o en su instalador, **no abras una
incidencia pública**. Usa el botón **Report a vulnerability** de la pestaña *Security* del
repositorio (aviso privado de GitHub). Indica qué versión usas, cómo reproducirlo y qué
impacto crees que tiene.

## Qué se considera dentro del alcance

- La app Openviu (`com.openviu.tv`) y los permisos que usa.
- El instalador para Windows (`tools/instalador`) y el script `tools/instalar-en-tele.ps1`.
- Los archivos publicados en *Releases*: comprueba siempre su huella con `SHA256SUMS.txt`.

## Verificar una descarga

```powershell
Get-FileHash Openviu-Instalador.zip -Algorithm SHA256
```

El resultado debe coincidir con la línea correspondiente de `SHA256SUMS.txt` de la misma
versión. El APK va firmado con el certificado de Openviu (CN=Openviu, O=BylliaStudio); su
huella SHA-256 aparece en las notas de cada versión.
