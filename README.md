# scripts-powershell

Automações e utilitários em PowerShell para uso no Windows.

## Scripts

### Limpeza/Limpar-ArquivosVazios.ps1

Remove recursivamente arquivos de 0 byte e, em seguida, as pastas que ficaram
vazias em consequência disso. Suporta simulação completa antes de executar.

    # Simula: lista arquivos e pastas que seriam removidos, sem apagar nada
    .\Limpar-ArquivosVazios.ps1 -WhatIf

    # Executa
    .\Limpar-ArquivosVazios.ps1 -Caminho "D:\Downloads"

    # Só arquivos, preservando as pastas
    .\Limpar-ArquivosVazios.ps1 -ManterPastasVazias

    # Com registro em arquivo
    .\Limpar-ArquivosVazios.ps1 -LogPath ".\limpeza.log"

Documentação completa: `Get-Help .\Limpar-ArquivosVazios.ps1 -Full`

## Convenções

Todo script `.ps1` deste repositório é salvo em **UTF-8 with BOM**. O Windows
PowerShell 5.1 lê arquivos de script como ANSI quando não há BOM, o que
corrompe acentos nas strings em tempo de interpretação. O `.editorconfig` na
raiz garante essa codificação automaticamente em editores compatíveis.

## Requisitos

Windows PowerShell 5.1 ou PowerShell 7 ou superior.