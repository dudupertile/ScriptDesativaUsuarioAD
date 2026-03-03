<#
.SYNOPSIS
    Script para gerenciar ativação/desativação automática de usuários do Active Directory
.DESCRIPTION
    Lê um arquivo CSV com código do usuário (no campo descrição do AD), data de saída e data de retorno
    Desativa usuários na data de saída e reativa na data de retorno
    Registra o resultado de cada execução no próprio arquivo e em log separado
.NOTES
    Arquivo CSV deve ter as colunas: Codigo, DataSaida, DataRetorno, Status, UltimaExecucao
#>

# Importa o módulo do Active Directory
Import-Module ActiveDirectory

# Caminho do arquivo CSV e Log
$arquivoCSV = "C:\Scripts\usuarios_ad.csv"
$arquivoLog = "C:\Scripts\usuarios_ad.log"

# Verifica se o arquivo existe
if (-not (Test-Path $arquivoCSV)) {
    Write-Host "Erro: Arquivo $arquivoCSV não encontrado!" -ForegroundColor Red
    exit
}

# Função para escrever no log
function Write-Log {
    param(
        [string]$Mensagem,
        [string]$Tipo = "INFO"
    )
    $timestamp = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
    $linhaLog = "[$timestamp] [$Tipo] $Mensagem"
    Add-Content -Path $arquivoLog -Value $linhaLog
}

# Inicia log de execução
Write-Log "==== INÍCIO DA EXECUÇÃO ===="

# Lê o arquivo CSV
$usuarios = Import-Csv -Path $arquivoCSV -Delimiter ";"

# Data atual
$dataAtual = Get-Date
$houveAlteracao = $false

# Processa cada usuário
foreach ($usuario in $usuarios) {
    $codigo = $usuario.Codigo
    $dataSaida = [DateTime]::ParseExact($usuario.DataSaida, "dd/MM/yyyy", $null)
    $dataRetorno = [DateTime]::ParseExact($usuario.DataRetorno, "dd/MM/yyyy", $null)
    
    try {
        # Verifica se o usuário existe no AD (busca pelo campo Description)
        $adUser = Get-ADUser -Filter {Description -eq $codigo} -Properties Enabled, Description -ErrorAction Stop
        if ($adUser.Count -gt 1) {
            throw "Mais de um usuário encontrado com o código '$codigo'"
        }
        if ($adUser.Count -eq 0) {
            throw "Nenhum usuário encontrado com o código '$codigo'"
        }
        $login = $adUser.SamAccountName
        
        # Lógica de ativação/desativação
        if ($dataAtual.Date -ge $dataSaida.Date -and $dataAtual.Date -lt $dataRetorno.Date) {
            # Período de ausência - desativar usuário
            if ($adUser.Enabled -eq $true) {
                Disable-ADAccount -Identity $login
                $usuario.Status = "SUCESSO - Usuário desativado"
                Write-Host "✓ Usuário $login (código: $codigo) desativado com sucesso" -ForegroundColor Green
                Write-Log "Usuário $login (código: $codigo) desativado com sucesso" "SUCESSO"
                $houveAlteracao = $true
            } else {
                $usuario.Status = "SUCESSO - Usuário já estava desativado"
                Write-Host "✓ Usuário $login já estava desativado" -ForegroundColor Yellow
                Write-Log "Usuário $login já estava desativado (sem alteração)" "INFO"
            }
        }
        elseif ($dataAtual.Date -ge $dataRetorno.Date) {
            # Data de retorno alcançada - ativar usuário
            if ($adUser.Enabled -eq $false) {
                Enable-ADAccount -Identity $login
                $usuario.Status = "SUCESSO - Usuário ativado"
                Write-Host "✓ Usuário $login ativado com sucesso" -ForegroundColor Green
                Write-Log "Usuário $login ativado com sucesso" "SUCESSO"
                $houveAlteracao = $true
            } else {
                $usuario.Status = "SUCESSO - Usuário já estava ativado"
                Write-Host "✓ Usuário $login já estava ativado" -ForegroundColor Yellow
                Write-Log "Usuário $login já estava ativado (sem alteração)" "INFO"
            }
        }
        else {
            # Fora do período - sem ação
            $usuario.Status = "SUCESSO - Fora do período de ação"
            Write-Host "○ Usuário $login fora do período de ação" -ForegroundColor Cyan
            Write-Log "Usuário $login fora do período de ação" "INFO"
        }
        
        $usuario.UltimaExecucao = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
        
    }
    catch {
        # Registra falha
        $usuario.Status = "FALHA - $($_.Exception.Message)"
        $usuario.UltimaExecucao = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
        Write-Host "✗ Erro ao processar usuário $login : $($_.Exception.Message)" -ForegroundColor Red
        Write-Log "Erro ao processar usuário $login : $($_.Exception.Message)" "ERRO"
        $houveAlteracao = $true
    }
}

# Salva as alterações no arquivo CSV
$usuarios | Export-Csv -Path $arquivoCSV -Delimiter ";" -NoTypeInformation -Encoding UTF8

# Finaliza log
if ($houveAlteracao) {
    Write-Log "Execução concluída COM ALTERAÇÕES. Arquivo CSV atualizado."
} else {
    Write-Log "Execução concluída SEM ALTERAÇÕES."
}
Write-Log "==== FIM DA EXECUÇÃO ====`n"

Write-Host "`nProcessamento concluído! Arquivo atualizado: $arquivoCSV" -ForegroundColor Cyan
Write-Host "Log salvo em: $arquivoLog" -ForegroundColor Cyan