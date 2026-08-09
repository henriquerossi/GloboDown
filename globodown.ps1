# Baixar-Video-FFmpeg-Fix.ps1
# Versão corrigida: mostra saída do ffprobe e usa UTF-8 para acentuação

chcp 65001

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# Função para escrever títulos
function Write-Title {
    param([string]$Text)
    Clear-Host
    Write-Host ('━' * 81) -ForegroundColor White
    Write-Host $Text -ForegroundColor Cyan
    Write-Host ('━' * 81) -ForegroundColor White
    Write-Host ''
}

# Pasta padrão de saída (Documentos do usuário)
$DocumentsPath = [Environment]::GetFolderPath('MyDocuments')

while ($true) {
    Write-Title "                     GloboDown                   "

    # 1. Solicita o Link do Vídeo
    $LINK_VIDEO = Read-Host "Link do vídeo (URL)"
    if ([string]::IsNullOrWhiteSpace($LINK_VIDEO)) {
        continue
    }

    # Mostra informações com ffprobe (sem suprimir saída)
    Clear-Host
    Write-Title "                     ESCOLHER A QUALIDADE                   "
    Write-Host ''
    Write-Host "Aguarde..."


# 2. Executa ffprobe e captura o JSON
$FFProbeOutput = .\ffprobe -v quiet -print_format json -show_streams -show_programs $LINK_VIDEO | ConvertFrom-Json

if (-not $FFProbeOutput) {
    Write-Error "Não foi possível obter dados do ffprobe."
    exit
}

# O JSON de saída agora só contém a seção 'streams' (e 'format'), onde 'program_id' está preenchido.
if (-not $FFProbeOutput -or -not $FFProbeOutput.streams) {
    Write-Error "Não foi possível obter dados do ffprobe ou nenhum stream encontrado."
    exit
}

# Função auxiliar para formatar o bitrate (de bits/s para kb/s)
function Format-Bitrate {
    param(
        [Parameter(Mandatory=$true)]
        [long]$Bitrate
    )
    return [math]::Round(($Bitrate / 1000), 0)
}

# --- ETAPA 1: Mapear Program ID para Variant Bitrate (CORRIGIDO) ---

# Cria um mapa: "VariantBitrate" -> "Program ID"
$programIdMap = @{}
if ($FFProbeOutput.programs) {
    # Itera sobre os programas (0, 1, 2, 3, 4...)
    $FFProbeOutput.programs | ForEach-Object {
        
        # Tenta extrair o Variant Bitrate da propriedade de Tags/Metadata
        $bitrate = $null
        
        # Tentativa 1: Acessar tags diretamente (mais provável)
        if ($_.tags -and $_.tags.variant_bitrate) {
            $bitrate = $_.tags.variant_bitrate
        }
        # Tentativa 2: Acessar metadata (menos provável, mas seguro)
        elseif ($_.metadata -and $_.metadata.variant_bitrate) {
            $bitrate = $_.metadata.variant_bitrate
        }
        
        # O program_id é o rótulo que queremos
        $id = $_.program_id
        
        if ($bitrate -and $id -ne $null) {
            # O ffprobe retorna o program_id como 0, 1, 2, 3, 4.
            $programIdMap[$bitrate] = $id
        }
    }
}

# --- O restante do script (ETAPA 2) permanece o mesmo ---
# A Etapa 2 agora usará este $programIdMap corrigido para rotular os grupos.

# --- ETAPA 2: Agrupar Streams pelo Variant Bitrate ---

# Agrupa os streams pela tag 'variant_bitrate' (o que funcionou para separar os grupos)
$streamsAgrupados = $FFProbeOutput.streams | Group-Object { $_.tags.variant_bitrate } | Sort-Object Name

    Clear-Host
    Write-Title "                     ESCOLHER A QUALIDADE                   "
# Itera sobre cada grupo
foreach ($grupo in $streamsAgrupados) {
    
    $bitrateVariant = $grupo.Name
    
    # Busca o ID original (0, 1, 2, 3, 4) no mapa criado
    $programIdDisplay = if ($programIdMap.ContainsKey($bitrateVariant)) {
        $programIdMap[$bitrateVariant]
    } else {
        "N/A (Não Mapeado)`n"
    }

    $bitrateKbs = if ($bitrateVariant) { Format-Bitrate $bitrateVariant } else { 'N/A' }

    # Encontra o stream de VÍDEO dentro do grupo atual
    $videoStream = $grupo.Group | Where-Object { $_.codec_type -eq "video" } | Select-Object -First 1
    
    $resolucaoCabecalho = ""
    if ($videoStream -and $videoStream.height) {
        $altura = [int]$videoStream.height
        $resolucaoCabecalho = "$($altura)p"

        # Lógica de cores solicitada
        if ($altura -ge 720) { $corResolucao = "Green" }
        elseif ($altura -ge 480) { $corResolucao = "Yellow" }
        else { $corResolucao = "Red" }
    } else {
        $resolucaoCabecalho = "N/A"
    }
    

    Write-Host "┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓"
    Write-Host "┃" -NoNewline
    Write-Host -NoNewline "PROGRAM ID: " -ForegroundColor Magenta
    write-Host -NoNewline "$programIdDisplay" -ForegroundColor Yellow
    
    # 3. Adiciona a Resolução ao lado do ID (destacada)
    if ($resolucaoCabecalho -ne "N/A") {
        Write-Host "                                                             $resolucaoCabecalho" -ForegroundColor $corResolucao
    } 
    Write-Host "┣━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┫"

    # Itera sobre os streams dentro deste programa
    foreach ($stream in ($grupo.Group | Sort-Object codec_type)) {
        $indiceStream = $stream.index
        $tipoCodec = $stream.codec_type
        $nomeCodec = $stream.codec_name
        
        
        # 2. Obtém o bitrate (se existir)
        # NOTA: O $stream.bit_rate é o 'bitrate' (não o 'variant_bitrate' na tag)
        $bitrateStreamKbs = if ($stream.bit_rate) { Format-Bitrate $stream.bit_rate } else { 'N/A' }
        
        # 3. Obtém o Variant Bitrate do stream
        $variantBitrateValue = if ($stream.tags -and $stream.tags.variant_bitrate) { $stream.tags.variant_bitrate } else { $null }
        $variantBitrateTag = if ($variantBitrateValue) { Format-Bitrate $variantBitrateValue } else { 'N/A' }


        # Constrói a linha de saída base
        Write-Host "┃" -NoNewline
        $linhaSaida = "[Stream #$indiceStream - $($tipoCodec.ToUpper())] $nomeCodec"

        # Adiciona informações específicas do tipo de stream
        switch ($tipoCodec) {
            "video" {


		# 1. Pega a fração (ex: 30/1 ou 60000/1001)
		$fps = "N/A"
		if ($stream.avg_frame_rate -and $stream.avg_frame_rate -ne "0/0") {
	        	# Divide a string na barra '/'
    			$parts = $stream.avg_frame_rate.Split('/')
    
    			# Se houver dois números e o de baixo não for zero, faz a divisão
    			if ($parts.Count -eq 2 -and [double]$parts[1] -ne 0) {
        			$fpsNum = [double]$parts[0] / [double]$parts[1]
        
        			# Arredonda para 2 casas decimais (ex: 29.97)
        			$fps = [math]::Round($fpsNum, 2)
    			}
		}

                $resolucao = "$($stream.width)x$($stream.height)" 
                $linhaSaida += " | Resolução: $resolucao"
		$linhaSaida += " | ${fps} fps"
                
                # --- LÓGICA DE FALLBACK APLICADA AQUI ---
                $bitrateDisplay = $bitrateStreamKbs
                 
                function Format-BitrateMb {
    						param(
        						[Parameter(Mandatory=$true)]
        						# Define como [double] para aceitar strings e garantir a precisão
        						[double]$variantBitrateValue
    						       )
   	 					# Divide o valor (agora tratado como double) por 1.000.000 e arredonda para 2 casas
    						return [math]::Truncate(($variantBitrateValue / 1000000) * 100) / 100
					   }

                if ($bitrateDisplay -eq 'N/A' -and $variantBitrateValue) {
                    # Se o bitrate do stream (N/A) estiver faltando, usa o Variant Bitrate como fallback.
                    $bitrateDisplay = (Format-Bitrate $variantBitrateValue)
                    $bitrateMbC = (Format-BitrateMb $variantBitrateValue)
                }
                $linhaSaida += " | Bitrate: {0:N2} Mbps" -f $bitrateMbC
                # ----------------------------------------
            }
            "audio" {
                $canaisRaw = if ($stream.channels) { [int]$stream.channels } else { 0 }
		$canaisTexto = switch ($canaisRaw) {
    			1 { "1.0 Mono" }
    			2 { "2.0 Estéreo" }
    			6 { "5.1 Surround" }
    			8 { "7.1 Surround" }
    			default { "$canaisRaw canais" }
		}
		
		$canais = if ($stream.channels) { $stream.channels } else { 'N/A' }
		# ÁUDIO: Sample Rate formatado com separador de milhar (ex: 48.000 Hz)
            	$sampleRateRaw = if ($stream.sample_rate) { [int]$stream.sample_rate } else { 0 }
            	$sampleRateFormatado = if ($sampleRateRaw -gt 0) { "{0:N0} Hz" -f $sampleRateRaw } else { "N/A" }
            
            	# Ajustando para o padrão brasileiro (ponto no milhar)
            	$sampleRateFinal = $sampleRateFormatado.Replace(",", ".")

                $linhaSaida += " | $canaisTexto"
                $linhaSaida += " | $sampleRateFinal"
            }

        }
        
        # Mantemos a tag Variant Bitrate separada para clareza
        # $linhaSaida += " | Variant Bitrate: $variantBitrateTag kb/s"


        Write-Host $linhaSaida
    }

    Write-Host "┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛"
    Write-Host ''

}

    # Escolher qualidade (ID numérico)
    do {
        $ESCOLHA_QUALIDADE = Read-Host "  Digite o número do ID"
        if ([string]::IsNullOrWhiteSpace($ESCOLHA_QUALIDADE)) {
            Write-Host "Opção inválida. Tente novamente." -ForegroundColor Red
            Start-Sleep -Seconds 2
            $validQual = $false
        }
        else {
            if ($ESCOLHA_QUALIDADE -match '^\d+$') {
                $validQual = $true
            }
            else {
                Write-Host "Opção inválida. Tente novamente." -ForegroundColor Red
                Start-Sleep -Seconds 2
                $validQual = $false
            }
        }
    } while (-not $validQual)

    Clear-Host
    # Tipo de download / nome do arquivo
    do {
        Write-Host ''
        Write-Host ('━' * 80) -ForegroundColor White
        Write-Host "                   TIPO DE DOWNLOAD                    " -ForegroundColor DarkYellow
        Write-Host ('━' * 80) -ForegroundColor White
	Write-Host ''
        Write-Host "   1. NOVELA"
        Write-Host "   2. OUTRO"
        Write-Host ''
        $TIPO_NOME = Read-Host "Digite 1 ou 2"
        if ($TIPO_NOME -eq '1' -or $TIPO_NOME -eq '2') { break }
        Write-Host "Opção inválida. Tente novamente." -ForegroundColor Red
        Start-Sleep -Seconds 2
    } while ($true)

    if ($TIPO_NOME -eq '1') {
        # Escolha da novela
        do {
            Clear-Host
            Write-Host ''
            Write-Host ('━' * 80) -ForegroundColor White
            Write-Host "                    ESCOLHA DA NOVELA                    " -ForegroundColor DarkYellow
            Write-Host ('━' * 80) -ForegroundColor White
	    Write-Host ''
            Write-Host "   1. Anjo Mau"
            Write-Host "   2. Vale Tudo"
	    Write-Host ''
            Write-Host "   7. Voltar"
            Write-Host ''
            $NOVELA_OPCAO = Read-Host "Digite o número da Novela"
            if ($NOVELA_OPCAO -eq '7') { break }
            switch ($NOVELA_OPCAO) {
                '1' { $NOME_NOVELA = 'Anjo Mau' }
                '2' { $NOME_NOVELA = 'Vale Tudo' }
                default {
                    Write-Host "Opção de Novela inválida." -ForegroundColor Red
                    Start-Sleep -Seconds 2
                    $NOME_NOVELA = $null
                }
            }
            if ($NOME_NOVELA) {
                Write-Host ''
                Write-Host ('━' * 60)
                Write-Host "Novela escolhida: " -NoNewline; Write-Host $NOME_NOVELA -ForegroundColor Cyan
                Write-Host ('━' * 60)
                Write-Host ''
                do {
                    $CAPITULO_NUMERO = Read-Host "Digite o número do capítulo"
                    if (-not [string]::IsNullOrWhiteSpace($CAPITULO_NUMERO)) { break }
                    Write-Host "O número do capítulo não pode estar em branco." -ForegroundColor Red
                    Start-Sleep -Seconds 2
                } while ($true)

                $NOME_ARQUIVO = "$NOME_NOVELA - Capítulo $CAPITULO_NUMERO.mp4"
                break
            }
        } while ($true)

        if ($NOVELA_OPCAO -eq '7') { continue } # volta ao início do loop principal
    }
    else {
        # Entrada nome manual
        do {
            Clear-Host
            Write-Host ''
            Write-Host ('━' * 80) -ForegroundColor White
            Write-Host "                        NOME MANUAL                        " -ForegroundColor DarkMagenta
            Write-Host ('━' * 80) -ForegroundColor White
            $NOME_ARQUIVO = Read-Host "Digite o nome do arquivo (sem caminho)"
            if (-not [string]::IsNullOrWhiteSpace($NOME_ARQUIVO)) { break }
            Write-Host "O nome do arquivo não pode estar vazio." -ForegroundColor Red
            Start-Sleep -Seconds 2
        } while ($true)
    }

    # INICIAR DOWNLOAD
    Clear-Host
    Write-Host ''
    Write-Host ('━' * 80) -ForegroundColor White
    Write-Host "                    INICIANDO O DOWNLOAD                       " -ForegroundColor Cyan
    Write-Host ('━' * 80) -ForegroundColor White
    Write-Host ''
    Start-Sleep -Seconds 2

    # Comando ffmpeg
    $OutputPath = Join-Path -Path $DocumentsPath -ChildPath $NOME_ARQUIVO
    $MapOption = "0:p:$ESCOLHA_QUALIDADE"

    try {
        .\ffmpeg -user_agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/100.0.4896.127 Safari/537.36" -i $LINK_VIDEO -hide_banner -map $MapOption -sn -c:v copy -c:a copy $OutputPath
    } catch {
        Write-Host "Erro ao executar ffmpeg. Verifique se ffmpeg está instalado e no PATH." -ForegroundColor Red
    }

    Write-Host ''
    Write-Host ('━' * 80) -ForegroundColor White
    Write-Host "                      DOWNLOAD CONCLUÍDO!                      " -ForegroundColor Green
    Write-Host ('━' * 80) -ForegroundColor White
    Write-Host ''
    Write-Host "Pressione Enter para baixar outro vídeo..."
    Read-Host | Out-Null
}