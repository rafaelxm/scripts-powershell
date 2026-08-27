<#
.SYNOPSIS
    Remove arquivos de 0 byte e diretórios vazios de forma recursiva.

.DESCRIPTION
    Varre o caminho informado, remove todos os arquivos com tamanho exatamente
    igual a 0 byte e, em seguida, remove as pastas que ficaram sem conteúdo
    (inclusive as que ficaram vazias em cascata, de dentro para fora).

    Suporta simulação completa via -WhatIf, incluindo a previsão de quais
    pastas ficariam vazias após a remoção dos arquivos.

.PARAMETER Caminho
    Diretório raiz da varredura. Padrão: C:\_Rafael\BKP

.PARAMETER IgnorarExtensao
    Extensões que nunca devem ser removidas, mesmo estando vazias.
    Exemplo: -IgnorarExtensao '.pdf','.zip'

.PARAMETER IncluirOcultos
    Inclui arquivos ocultos e de sistema na varredura de arquivos vazios.

.PARAMETER ManterPastasVazias
    Desliga a remoção de pastas. Apenas os arquivos vazios são removidos.

.PARAMETER LogPath
    Caminho de um arquivo de log para registrar a execução.

.EXAMPLE
    .\Limpar-ArquivosVazios.ps1 -WhatIf
    Mostra todos os arquivos e todas as pastas que seriam removidos, sem apagar nada.

.EXAMPLE
    .\Limpar-ArquivosVazios.ps1 -Caminho 'D:\Downloads' -LogPath '.\limpeza.log'

.EXAMPLE
    .\Limpar-ArquivosVazios.ps1 -ManterPastasVazias
    Comportamento da versão 1.1: remove só os arquivos.

.NOTES
    Autor  : Rafael
    Versão : 1.2
    Salvar SEMPRE como UTF-8 with BOM para os acentos funcionarem no
    Windows PowerShell 5.1.
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Position = 0)]
    [ValidateNotNullOrEmpty()]
    [string]$Caminho = 'C:\_Rafael\BKP',

    [string[]]$IgnorarExtensao = @(),

    [switch]$IncluirOcultos,

    [switch]$ManterPastasVazias,

    [string]$LogPath
)

# ---------------------------------------------------------------------------
# Infraestrutura
# ---------------------------------------------------------------------------

$linhasLog = New-Object System.Collections.Generic.List[string]

function Write-Etapa {
    param(
        [string]$Texto,
        [string]$Cor = 'Gray'
    )
    Write-Host $Texto -ForegroundColor $Cor
    $script:linhasLog.Add(('{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $Texto))
}

# Percorre a árvore de baixo para cima e devolve $true se a pasta ficaria vazia
# depois que os arquivos da lista fossem apagados. Usada apenas no modo -WhatIf.
function Test-PastaFicariaVazia {
    [OutputType([bool])]
    param(
        [string]$Pasta,
        [System.Collections.Generic.HashSet[string]]$ArquivosRemovidos,
        [System.Collections.Generic.List[string]]$Acumulador
    )

    $vazia = $true

    try {
        foreach ($sub in [System.IO.Directory]::EnumerateDirectories($Pasta)) {
            if (Test-PastaFicariaVazia -Pasta $sub -ArquivosRemovidos $ArquivosRemovidos -Acumulador $Acumulador) {
                $Acumulador.Add($sub)
            }
            else {
                $vazia = $false
            }
        }

        foreach ($arquivo in [System.IO.Directory]::EnumerateFiles($Pasta)) {
            if (-not $ArquivosRemovidos.Contains($arquivo)) {
                $vazia = $false
            }
        }
    }
    catch {
        # Sem permissão de leitura. Por segurança, trata como não vazia.
        $vazia = $false
    }

    return $vazia
}

# ---------------------------------------------------------------------------
# Preparação
# ---------------------------------------------------------------------------

if (-not (Test-Path -LiteralPath $Caminho)) {
    Write-Host "Diretório não encontrado: $Caminho" -ForegroundColor Red
    return
}

$raiz   = (Resolve-Path -LiteralPath $Caminho).Path.TrimEnd('\')
$inicio = Get-Date

Write-Etapa "Varredura iniciada em: $raiz" 'Cyan'
if ($IgnorarExtensao.Count -gt 0) {
    Write-Etapa "Extensões preservadas: $($IgnorarExtensao -join ', ')" 'DarkGray'
}
if ($ManterPastasVazias) {
    Write-Etapa 'Pastas vazias serão preservadas.' 'DarkGray'
}
if ($WhatIfPreference) {
    Write-Etapa 'Modo simulação (-WhatIf): nada será removido.' 'Magenta'
}

# ---------------------------------------------------------------------------
# Etapa 1: arquivos vazios
# ---------------------------------------------------------------------------

$busca = @{
    LiteralPath = $raiz
    File        = $true
    Recurse     = $true
    ErrorAction = 'SilentlyContinue'
}
if ($IncluirOcultos) { $busca['Force'] = $true }

$vazios = @(
    Get-ChildItem @busca -ErrorVariable inacessiveis |
        Where-Object { $_.Length -eq 0 -and $IgnorarExtensao -notcontains $_.Extension }
)

Write-Etapa "Arquivos vazios encontrados: $($vazios.Count)" 'Cyan'

$removidos = 0
$falhas    = 0

foreach ($arquivo in $vazios) {
    if ($PSCmdlet.ShouldProcess($arquivo.FullName, 'Remover arquivo vazio')) {
        try {
            Remove-Item -LiteralPath $arquivo.FullName -Force -ErrorAction Stop
            $removidos++
            Write-Etapa "  [ARQ]  $($arquivo.FullName)" 'Yellow'
        }
        catch {
            $falhas++
            Write-Etapa "  [ERRO] $($arquivo.FullName) :: $($_.Exception.Message)" 'Red'
        }
    }
}

# ---------------------------------------------------------------------------
# Etapa 2: pastas vazias
# ---------------------------------------------------------------------------

$pastasRemovidas = 0

if (-not $ManterPastasVazias) {

    if ($WhatIfPreference) {

        # Nenhum arquivo foi realmente apagado, então o disco ainda não reflete
        # o resultado. A previsão é calculada em memória.
        $conjunto = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($arquivo in $vazios) { [void]$conjunto.Add($arquivo.FullName) }

        $previstas = New-Object System.Collections.Generic.List[string]
        [void](Test-PastaFicariaVazia -Pasta $raiz -ArquivosRemovidos $conjunto -Acumulador $previstas)

        Write-Etapa "Pastas que ficariam vazias: $($previstas.Count)" 'Cyan'
        foreach ($pasta in $previstas) {
            Write-Etapa "  [DIR]  $pasta" 'DarkYellow'
            $pastasRemovidas++
        }
    }
    else {

        # Loop até estabilizar, para tratar o efeito cascata: uma pasta que só
        # continha subpastas vazias também passa a ficar vazia.
        do {
            $pastasVazias = @(
                Get-ChildItem -LiteralPath $raiz -Directory -Recurse -Force -ErrorAction SilentlyContinue |
                    Where-Object { -not (Get-ChildItem -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue) } |
                    Sort-Object { $_.FullName.Length } -Descending
            )

            foreach ($pasta in $pastasVazias) {
                if ($PSCmdlet.ShouldProcess($pasta.FullName, 'Remover pasta vazia')) {
                    try {
                        Remove-Item -LiteralPath $pasta.FullName -Force -ErrorAction Stop
                        $pastasRemovidas++
                        Write-Etapa "  [DIR]  $($pasta.FullName)" 'DarkYellow'
                    }
                    catch {
                        $falhas++
                        Write-Etapa "  [ERRO] $($pasta.FullName) :: $($_.Exception.Message)" 'Red'
                    }
                }
            }
        } while ($pastasVazias.Count -gt 0)
    }
}

# ---------------------------------------------------------------------------
# Resumo
# ---------------------------------------------------------------------------

$duracao = (Get-Date) - $inicio
$rotulo  = if ($WhatIfPreference) { 'seriam removidos' } else { 'removidos' }

Write-Etapa ''
Write-Etapa '--------------------------------------------' 'Green'
Write-Etapa "Arquivos $rotulo ....: $removidos"             'Green'
if (-not $ManterPastasVazias) {
    Write-Etapa "Pastas $rotulo ......: $pastasRemovidas"   'Green'
}
Write-Etapa "Falhas ...............: $falhas"               'Green'
if ($inacessiveis.Count -gt 0) {
    Write-Etapa "Caminhos inacessíveis : $($inacessiveis.Count)" 'DarkGray'
}
Write-Etapa ("Tempo total ..........: {0:mm\:ss\.fff}" -f $duracao) 'Green'
Write-Etapa '--------------------------------------------' 'Green'

if ($LogPath) {
    $linhasLog | Out-File -FilePath $LogPath -Encoding UTF8 -Append
    Write-Host "Log gravado em: $LogPath" -ForegroundColor DarkCyan
}