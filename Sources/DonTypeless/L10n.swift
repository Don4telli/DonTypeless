import Foundation

/// Languages the interface can be shown in. Independent from the dictation
/// language: you can read the app in Spanish and dictate in English.
enum UILanguage: String, Codable, CaseIterable, Identifiable {
    case pt, en, es

    var id: String { rawValue }
    var flag: String {
        switch self {
        case .pt: "🇧🇷"
        case .en: "🇺🇸"
        case .es: "🇪🇸"
        }
    }
    var name: String {
        switch self {
        case .pt: "Português"
        case .en: "English"
        case .es: "Español"
        }
    }

    /// First run follows macOS; anything that is not translated gets English.
    static func matching(_ preferred: [String]) -> UILanguage {
        guard let first = preferred.first?.lowercased() else { return .en }
        return allCases.first { first.hasPrefix($0.rawValue) } ?? .en
    }
    static var systemDefault: UILanguage { matching(Locale.preferredLanguages) }
}

enum L10n {
    /// Mirrors `AppSettings.uiLanguage`; `LocalStore` is the only writer.
    nonisolated(unsafe) static var current = UILanguage.systemDefault

    static var locale: Locale { Locale(identifier: current.rawValue) }

    /// English text is the key. Text with no entry (provider messages, model
    /// names) is returned unchanged.
    static func text(_ english: String, in language: UILanguage) -> String {
        guard language != .en, let entry = table[english] else { return english }
        return language == .pt ? entry.pt : entry.es
    }
}

func tr(_ english: String) -> String { L10n.text(english, in: L10n.current) }

func trf(_ english: String, _ arguments: CVarArg...) -> String {
    String(format: tr(english), arguments: arguments)
}

extension L10n {
    static let table: [String: (pt: String, es: String)] = [
        // Sidebar
        "Home": ("Início", "Inicio"),
        "History": ("Histórico", "Historial"),
        "Dictionary": ("Dicionário", "Diccionario"),
        "Settings": ("Ajustes", "Ajustes"),
        "Interface language": ("Idioma da interface", "Idioma de la interfaz"),
        "Private by design": ("Privado por padrão", "Privado por diseño"),
        "Cloud engine on": ("Nuvem ativada", "Nube activada"),
        "Audio never leaves this Mac.": ("O áudio nunca sai deste Mac.", "El audio nunca sale de este Mac."),
        "Audio is sent to Deepgram.": ("O áudio é enviado ao Deepgram.", "El audio se envía a Deepgram."),

        // Home
        "Audio stays local": ("O áudio fica no Mac", "El audio se queda en el Mac"),
        "Audio goes to Deepgram": ("O áudio vai para o Deepgram", "El audio va a Deepgram"),
        "Never auto-sends": ("Nunca envia sozinho", "Nunca envía solo"),
        "History stays local": ("O histórico fica no Mac", "El historial se queda en el Mac"),
        "Press the shortcut again to finish.": ("Aperte o atalho de novo para terminar.", "Pulsa el atajo otra vez para terminar."),
        "Finish recording": ("Terminar gravação", "Terminar grabación"),
        "Start dictating": ("Começar a ditar", "Empezar a dictar"),
        "Cancel": ("Cancelar", "Cancelar"),
        "Output mode": ("Modo de saída", "Modo de salida"),
        "Dictation failed": ("O ditado falhou", "El dictado falló"),
        "Direct paste is off": ("A colagem direta está desligada", "El pegado directo está desactivado"),
        "macOS blocks ⌘V until DonTypeless is allowed in Privacy & Security → Accessibility.": ("O macOS bloqueia o ⌘V até você permitir o DonTypeless em Privacidade e Segurança → Acessibilidade.", "macOS bloquea ⌘V hasta que permitas DonTypeless en Privacidad y seguridad → Accesibilidad."),
        "Grant access": ("Permitir acesso", "Permitir acceso"),
        "System status": ("Estado do sistema", "Estado del sistema"),
        "Permissions and local engine": ("Permissões e motor local", "Permisos y motor local"),
        "Check the permissions DonTypeless needs to record and paste.": ("Confira as permissões de que o DonTypeless precisa para gravar e colar.", "Revisa los permisos que DonTypeless necesita para grabar y pegar."),
        "Microphone": ("Microfone", "Micrófono"),
        "Paste access": ("Acesso para colar", "Acceso para pegar"),
        "Last run": ("Último ditado", "Último dictado"),
        "Where the time went": ("Onde o tempo foi gasto", "En qué se fue el tiempo"),
        "Speech captured": ("Fala captada", "Voz captada"),
        "Preparation": ("Preparação", "Preparación"),
        "Transcription": ("Transcrição", "Transcripción"),
        "Formatting": ("Formatação", "Formato"),
        "Paste / fallback": ("Colar / copiar", "Pegar / copiar"),
        "Total": ("Total", "Total"),
        "Real-time factor": ("Fator de tempo real", "Factor de tiempo real"),
        "Processing time per second of speech — the fair number to compare across engines, since it already discounts how long you talked. 1.00× keeps up with your speech; lower is faster than real time.": ("Tempo de processamento por segundo de fala: o número justo para comparar motores, pois já desconta quanto você falou. 1,00× acompanha a sua fala; menos que isso é mais rápido que o tempo real.", "Tiempo de procesamiento por segundo de voz: el número justo para comparar motores, porque ya descuenta cuánto hablaste. 1,00× va al ritmo de tu voz; menos es más rápido que el tiempo real."),
        "Timing appears here after your next completed dictation.": ("Os tempos aparecem aqui depois do próximo ditado.", "Los tiempos aparecen aquí tras tu próximo dictado."),
        "Stats": ("Estatísticas", "Estadísticas"),
        "All-time, across every dictation": ("Desde o início, em todos os ditados", "Desde el inicio, en todos los dictados"),
        "Stats appear here after your first completed dictation.": ("As estatísticas aparecem aqui depois do primeiro ditado.", "Las estadísticas aparecen aquí tras tu primer dictado."),
        "Dictations": ("Ditados", "Dictados"),
        "Total spoken": ("Total falado", "Total hablado"),
        "Total words": ("Total de palavras", "Total de palabras"),
        "Avg. real-time factor": ("Fator médio", "Factor medio"),
        "Time saved vs. typing": ("Tempo poupado", "Tiempo ahorrado"),
        "Dictionary entries": ("Termos no dicionário", "Términos guardados"),
        "Listening…": ("Ouvindo…", "Escuchando…"),
        "Processing…": ("Processando…", "Procesando…"),
        "Ready when you are": ("Pronto quando você quiser", "Listo cuando quieras"),
        "Speak. Refine. Paste.": ("Fale. Refine. Cole.", "Habla. Pule. Pega."),

        // Status and capsule
        "Ready": ("Pronto", "Listo"),
        "Recording": ("Gravando", "Grabando"),
        "Cancelled": ("Cancelado", "Cancelado"),
        "Needs attention": ("Precisa de atenção", "Requiere atención"),
        "Capsule preview": ("Prévia da cápsula", "Vista previa de la cápsula"),
        "Transcribing": ("Transcrevendo", "Transcribiendo"),
        "Formatting text": ("Formatando o texto", "Dando formato al texto"),
        "Pasting text": ("Colando o texto", "Pegando el texto"),
        "Pasted": ("Colado", "Pegado"),
        "Copied — press ⌘V": ("Copiado: aperte ⌘V", "Copiado: pulsa ⌘V"),
        "Copied — Paste access is off": ("Copiado: sem acesso para colar", "Copiado: sin acceso para pegar"),
        "Text went straight into the focused field.": ("O texto foi direto para o campo ativo.", "El texto fue directo al campo activo."),
        "No editable field was in focus.": ("Nenhum campo editável estava ativo.", "No había ningún campo editable activo."),
        "Grant Accessibility so DonTypeless can paste.": ("Permita a Acessibilidade para o DonTypeless poder colar.", "Permite la Accesibilidad para que DonTypeless pueda pegar."),
        "Quick guide": ("Guia rápido", "Guía rápida"),
        "Press the shortcut to start recording. Press it again or use ✓ to transcribe. Use × or Esc to cancel. Hold it to show this guide. DonTypeless never presses Return or sends your text.": ("Aperte o atalho para começar a gravar. Aperte de novo ou use ✓ para transcrever. Use × ou Esc para cancelar. Segure para ver este guia. O DonTypeless nunca aperta Return nem envia o seu texto.", "Pulsa el atajo para empezar a grabar. Púlsalo otra vez o usa ✓ para transcribir. Usa × o Esc para cancelar. Mantenlo pulsado para ver esta guía. DonTypeless nunca pulsa Return ni envía tu texto."),
        "Got it": ("Entendi", "Entendido"),

        // Output modes
        "Format": ("Formatar", "Formatear"),
        "Interpret": ("Interpretar", "Interpretar"),
        "Raw speech": ("Fala crua", "Voz literal"),

        // History
        "Last 3 hours": ("Últimas 3 horas", "Últimas 3 horas"),
        "Last 24 hours": ("Últimas 24 horas", "Últimas 24 horas"),
        "Last 3 days": ("Últimos 3 dias", "Últimos 3 días"),
        "Last week": ("Última semana", "Última semana"),
        "Last fortnight": ("Últimos 14 dias", "Últimos 14 días"),
        "Last month": ("Último mês", "Último mes"),
        "Last year": ("Último ano", "Último año"),
        "Older": ("Mais antigos", "Más antiguos"),
        "Every completed dictation, stored only on this Mac.": ("Todos os ditados concluídos, guardados só neste Mac.", "Todos los dictados completados, guardados solo en este Mac."),
        "Search transcripts": ("Buscar nos ditados", "Buscar en los dictados"),
        "Delete all": ("Apagar tudo", "Borrar todo"),
        "No transcripts": ("Nenhum ditado", "Ningún dictado"),
        "Completed dictations will appear here.": ("Os ditados concluídos aparecem aqui.", "Los dictados completados aparecerán aquí."),
        "Delete all local history?": ("Apagar todo o histórico local?", "¿Borrar todo el historial local?"),
        "Copied": ("Copiado", "Copiado"),
        "Copy": ("Copiar", "Copiar"),
        "Delete transcript": ("Apagar ditado", "Borrar dictado"),
        "%@ spoken": ("%@ de fala", "%@ de voz"),
        "%@ to paste": ("%@ até colar", "%@ hasta pegar"),
        "%d words": ("%d palavras", "%d palabras"),
        "%d wpm": ("%d ppm", "%d ppm"),

        // Dictionary
        "Names and terms taught to both local Whisper and the formatter.": ("Nomes e termos ensinados ao Whisper local e ao formatador.", "Nombres y términos que aprenden el Whisper local y el formateador."),
        "These terms now bias speech recognition too": ("Estes termos também ajudam no reconhecimento de fala", "Estos términos también ayudan al reconocimiento de voz"),
        "DonTypeless sends them to whisper-cli as an initial prompt, so unusual names are recognised instead of only corrected afterwards.": ("O DonTypeless os envia ao whisper-cli como prompt inicial, então nomes incomuns são reconhecidos em vez de só corrigidos depois.", "DonTypeless los envía a whisper-cli como prompt inicial, así los nombres poco comunes se reconocen en vez de solo corregirse después."),
        "Name or custom term": ("Nome ou termo próprio", "Nombre o término propio"),
        "Add": ("Adicionar", "Añadir"),
        "Term": ("Termo", "Término"),
        "Delete term": ("Apagar termo", "Borrar término"),

        // Settings: behavior
        "Shortcut, local engine, and the router used for formatting.": ("Atalho, motor local e o provedor usado na formatação.", "Atajo, motor local y el proveedor usado para el formato."),
        "Audio and raw Whisper output are temporary and stay on this Mac. Only raw transcript text is sent once to the selected formatting provider, which may apply its own data policy.": ("O áudio e a saída bruta do Whisper são temporários e ficam neste Mac. Só o texto bruto é enviado, uma vez, ao provedor de formatação escolhido, que pode ter a própria política de dados.", "El audio y la salida en bruto de Whisper son temporales y se quedan en este Mac. Solo el texto en bruto se envía, una vez, al proveedor de formato elegido, que puede tener su propia política de datos."),
        "The cloud engine is on: audio is sent to Deepgram, and the transcript text is sent once to the selected formatting provider. Each may apply its own data policy.": ("O motor na nuvem está ligado: o áudio é enviado ao Deepgram, e o texto é enviado uma vez ao provedor de formatação escolhido. Cada um pode ter a própria política de dados.", "El motor en la nube está activado: el audio se envía a Deepgram y el texto se envía una vez al proveedor de formato elegido. Cada uno puede tener su propia política de datos."),
        "Shortcut & behavior": ("Atalho e comportamento", "Atajo y comportamiento"),
        "Control how dictation starts and where text goes.": ("Defina como o ditado começa e para onde vai o texto.", "Define cómo empieza el dictado y adónde va el texto."),
        "Global shortcut": ("Atalho global", "Atajo global"),
        "Fn (hold)": ("Fn", "Fn"),
        "Control + Option (hold)": ("Control + Option", "Control + Option"),
        "Fn can conflict with other apps' own shortcuts and macOS's built-in dictation or emoji picker. Switch to Control+Option if it stops triggering reliably.": ("O Fn pode entrar em conflito com atalhos de outros apps e com o ditado ou os emojis do macOS. Mude para Control+Option se ele parar de responder bem.", "Fn puede entrar en conflicto con atajos de otras apps y con el dictado o los emojis de macOS. Cambia a Control+Option si deja de responder bien."),
        "Show floating capsule": ("Mostrar cápsula flutuante", "Mostrar cápsula flotante"),
        "Paste into the focused field": ("Colar no campo ativo", "Pegar en el campo activo"),
        "When on, DonTypeless returns focus to the app you were using and sends ⌘V. The text is always left on the clipboard as a fallback — it never opens a dialog.": ("Quando ligado, o DonTypeless volta para o app que você usava e envia ⌘V. O texto sempre fica na área de transferência como reserva, sem abrir nenhuma janela.", "Cuando está activado, DonTypeless vuelve a la app que usabas y envía ⌘V. El texto siempre queda en el portapapeles como respaldo, sin abrir ninguna ventana."),
        "Accessibility access is off": ("O acesso à Acessibilidade está desligado", "El acceso a Accesibilidad está desactivado"),
        "Without it macOS blocks the ⌘V keystroke, so dictations can only be copied.": ("Sem ele, o macOS bloqueia o ⌘V e os ditados só podem ser copiados.", "Sin él, macOS bloquea ⌘V y los dictados solo se pueden copiar."),
        "Open Accessibility settings": ("Abrir ajustes de Acessibilidade", "Abrir ajustes de Accesibilidad"),
        "Dictation language": ("Idioma do ditado", "Idioma del dictado"),
        "Automatic": ("Automático", "Automático"),
        "Naming your language explicitly is both faster and more accurate than automatic detection.": ("Escolher o idioma é mais rápido e mais preciso que a detecção automática.", "Elegir el idioma es más rápido y más preciso que la detección automática."),

        // Settings: Whisper
        "Local Whisper": ("Whisper local", "Whisper local"),
        "Speech-to-text runs on this Mac. Audio is not uploaded.": ("A transcrição roda neste Mac. O áudio não é enviado.", "La transcripción se ejecuta en este Mac. El audio no se envía."),
        "Used as the fallback while the Deepgram cloud engine is on.": ("Usado como reserva enquanto o motor Deepgram, na nuvem, está ligado.", "Se usa como respaldo mientras el motor Deepgram, en la nube, está activado."),
        "whisper-cli required": ("Falta o whisper-cli", "Falta whisper-cli"),
        "Whisper model required": ("Falta um modelo do Whisper", "Falta un modelo de Whisper"),
        "Local Whisper ready": ("Whisper local pronto", "Whisper local listo"),
        "%d threads": ("%d threads", "%d hilos"),
        "Captured through the system voice-processing chain: echo cancellation, noise suppression and automatic gain, then normalised before transcription.": ("Captado pelo processamento de voz do sistema: cancelamento de eco, redução de ruído e ganho automático, e normalizado antes da transcrição.", "Captado con el procesamiento de voz del sistema: cancelación de eco, reducción de ruido y ganancia automática, y normalizado antes de transcribir."),
        "Recognition model": ("Modelo de reconhecimento", "Modelo de reconocimiento"),
        "Download failed": ("O download falhou", "La descarga falló"),
        "The download produced no data.": ("O download não trouxe dados.", "La descarga no trajo datos."),
        "Capture format": ("Formato de captura", "Formato de captura"),
        "Lossless, exactly what Whisper consumes.": ("Sem perdas, exatamente o que o Whisper usa.", "Sin pérdidas, justo lo que usa Whisper."),
        "Smaller file. Encoded then decoded again, so quality can only drop.": ("Arquivo menor. É codificado e decodificado, então a qualidade só pode cair.", "Archivo más pequeño. Se codifica y decodifica, así que la calidad solo puede bajar."),
        "MP3 needs lame or ffmpeg installed; macOS cannot encode MP3 on its own.": ("MP3 precisa do lame ou do ffmpeg instalado; o macOS não codifica MP3 sozinho.", "MP3 necesita lame o ffmpeg instalado; macOS no codifica MP3 por sí solo."),
        "Voice activity detection": ("Detecção de voz", "Detección de voz"),
        "Skip silence before transcribing": ("Pular o silêncio antes de transcrever", "Omitir el silencio antes de transcribir"),
        "Uses Silero VAD to drop silence and breathing, which reduces invented filler during pauses. Especially useful on a built-in microphone.": ("Usa o Silero VAD para cortar silêncio e respiração, o que reduz texto inventado nas pausas. Útil principalmente no microfone embutido.", "Usa Silero VAD para quitar silencio y respiración, lo que reduce texto inventado en las pausas. Útil sobre todo con el micrófono integrado."),
        "Remove": ("Remover", "Quitar"),
        "Download · 0.9 MB": ("Baixar · 0,9 MB", "Descargar · 0,9 MB"),
        "Transcription engine": ("Motor de transcrição", "Motor de transcripción"),
        "Use faster-whisper (CTranslate2) engine": ("Usar o motor faster-whisper (CTranslate2)", "Usar el motor faster-whisper (CTranslate2)"),
        "Runs locally and keeps the model in memory, which is usually faster than whisper.cpp. Needs the optional Python setup from the README. Falls back to whisper.cpp automatically if the local server can't start.": ("Roda no Mac e mantém o modelo na memória, o que costuma ser mais rápido que o whisper.cpp. Precisa da instalação opcional do Python descrita no README. Volta sozinho para o whisper.cpp se o servidor local não iniciar.", "Se ejecuta en el Mac y mantiene el modelo en memoria, lo que suele ser más rápido que whisper.cpp. Necesita la instalación opcional de Python descrita en el README. Vuelve solo a whisper.cpp si el servidor local no arranca."),
        "Use Deepgram (cloud)": ("Usar o Deepgram (nuvem)", "Usar Deepgram (nube)"),
        "No DEEPGRAM_API_KEY found. Add it to ~/.dontypeless.env — until then this falls back to whisper.cpp.": ("DEEPGRAM_API_KEY não encontrada. Coloque-a em ~/.dontypeless.env; até lá, o whisper.cpp é usado.", "No se encontró DEEPGRAM_API_KEY. Añádela a ~/.dontypeless.env; hasta entonces se usa whisper.cpp."),
        "Sends your audio to Deepgram's servers. Latency stays low regardless of audio length, but it needs network and spends paid quota per dictation. Falls back to whisper.cpp on any failure. Turning this on switches off the faster-whisper engine.": ("Envia o seu áudio aos servidores do Deepgram. A demora é baixa mesmo em áudios longos, mas precisa de rede e gasta cota paga a cada ditado. Volta para o whisper.cpp em qualquer falha. Ligar esta opção desliga o motor faster-whisper.", "Envía tu audio a los servidores de Deepgram. La espera es baja incluso con audios largos, pero necesita red y gasta cuota de pago en cada dictado. Vuelve a whisper.cpp ante cualquier fallo. Al activarlo se desactiva el motor faster-whisper."),
        "Choose whisper-cli manually": ("Escolher o whisper-cli", "Elegir whisper-cli"),
        "Choose a model file": ("Escolher um arquivo de modelo", "Elegir un archivo de modelo"),
        "Executable": ("Executável", "Ejecutable"),
        "whisper-cli is not installed or selected.": ("O whisper-cli não está instalado nem selecionado.", "whisper-cli no está instalado ni seleccionado."),
        "Choose whisper-cli": ("Escolha o whisper-cli", "Elige whisper-cli"),
        "Choose a GGML Whisper model": ("Escolha um modelo GGML do Whisper", "Elige un modelo GGML de Whisper"),
        "IN USE": ("EM USO", "EN USO"),
        "Use": ("Usar", "Usar"),
        "Download": ("Baixar", "Descargar"),
        "Fastest, lowest accuracy. English-leaning.": ("O mais rápido e menos preciso. Melhor em inglês.", "El más rápido y menos preciso. Mejor en inglés."),
        "Slightly better than Tiny, still misses names.": ("Um pouco melhor que o Tiny, mas ainda erra nomes.", "Algo mejor que Tiny, pero aún falla con nombres."),
        "Good multilingual accuracy at low latency.": ("Boa precisão em vários idiomas, com pouca demora.", "Buena precisión en varios idiomas, con poca espera."),
        "Higher accuracy. Noticeably slower on CPU.": ("Mais preciso. Bem mais lento na CPU.", "Más preciso. Bastante más lento en CPU."),
        "Best accuracy, much faster than Medium.": ("O mais preciso, e bem mais rápido que o Medium.", "El más preciso, y mucho más rápido que Medium."),

        // Settings: formatting
        "Text formatting": ("Formatação do texto", "Formato del texto"),
        "The router used only to clean the local transcript.": ("O provedor usado só para limpar a transcrição.", "El proveedor usado solo para limpiar la transcripción."),
        "Provider": ("Provedor", "Proveedor"),
        "%@ API key — stored in Keychain": ("Chave de API do %@, guardada nas Chaves do macOS", "Clave de API de %@, guardada en el Llavero"),
        "Save or update key": ("Salvar ou trocar chave", "Guardar o cambiar clave"),
        "Import legacy key…": ("Importar chave antiga…", "Importar clave antigua…"),
        "Remove current key…": ("Remover chave atual…", "Quitar clave actual…"),
        "Keychain actions": ("Ações da chave", "Acciones de la clave"),
        "Remove %@ key from Keychain?": ("Remover a chave do %@ das Chaves do macOS?", "¿Quitar la clave de %@ del Llavero?"),
        "Remove key": ("Remover chave", "Quitar clave"),
        "Saved securely in Keychain.": ("Salva com segurança nas Chaves.", "Guardada de forma segura en el Llavero."),
        "Legacy key copied to DonTypeless Keychain service.": ("Chave antiga copiada para o DonTypeless.", "Clave antigua copiada a DonTypeless."),
        "No legacy key found.": ("Nenhuma chave antiga encontrada.", "No se encontró ninguna clave antigua."),
        "Key removed from Keychain.": ("Chave removida.", "Clave quitada."),
        "Keychain error (%d)": ("Erro nas Chaves do macOS (%d)", "Error del Llavero (%d)"),
        "Update catalog": ("Atualizar catálogo", "Actualizar catálogo"),
        "Selected model ID": ("ID do modelo escolhido", "ID del modelo elegido"),
        "Known-good chat models": ("Modelos de chat recomendados", "Modelos de chat recomendados"),
        "Confirm availability with “Update catalog” for your provider.": ("Confirme em “Atualizar catálogo” se o seu provedor tem o modelo.", "Confirma en “Actualizar catálogo” si tu proveedor tiene el modelo."),
        "Model ID is not in the current catalog": ("O ID do modelo não está no catálogo atual", "El ID del modelo no está en el catálogo actual"),
        "You can keep it or choose another model above.": ("Você pode mantê-lo ou escolher outro acima.", "Puedes mantenerlo o elegir otro arriba."),
        "Save the provider key, then update the catalog.": ("Salve a chave do provedor e atualize o catálogo.", "Guarda la clave del proveedor y actualiza el catálogo."),
        "Loading models…": ("Carregando modelos…", "Cargando modelos…"),
        "No models found": ("Nenhum modelo encontrado", "No se encontraron modelos"),
        "The provider returned an empty catalog.": ("O provedor devolveu um catálogo vazio.", "El proveedor devolvió un catálogo vacío."),
        "Default model": ("Modelo padrão", "Modelo predeterminado"),
        "Free": ("Grátis", "Gratis"),
        "Paid": ("Pagos", "De pago"),
        "This looks like a translation model": ("Este parece ser um modelo de tradução", "Parece un modelo de traducción"),
        "Machine-translation models ignore instructions and rewrite your dictation into another language. Choose a general instruction-following chat model instead.": ("Modelos de tradução ignoram instruções e reescrevem o ditado em outro idioma. Escolha um modelo de chat geral.", "Los modelos de traducción ignoran las instrucciones y reescriben el dictado en otro idioma. Elige un modelo de chat general."),
        "This model is not a chat model": ("Este não é um modelo de chat", "Este no es un modelo de chat"),
        "Embedding, reranking, speech and image models cannot format text. Choose a general instruction-following chat model.": ("Modelos de embedding, reranking, voz e imagem não formatam texto. Escolha um modelo de chat geral.", "Los modelos de embedding, reranking, voz e imagen no dan formato al texto. Elige un modelo de chat general."),
        "Very small model": ("Modelo muito pequeno", "Modelo muy pequeño"),
        "Models under roughly 8B parameters often break the formatting contract and start answering your dictation. A mid-size instruct model is more reliable.": ("Modelos com menos de uns 8B de parâmetros costumam desobedecer e responder ao ditado. Um modelo médio é mais confiável.", "Los modelos de menos de unos 8B de parámetros suelen desobedecer y responder al dictado. Un modelo mediano es más fiable."),

        // Formatting guard
        "The model replied like a chatbot instead of editing the text.": ("O modelo respondeu como um chatbot em vez de editar o texto.", "El modelo respondió como un chatbot en vez de editar el texto."),
        "The model answered your dictated question instead of formatting it.": ("O modelo respondeu à pergunta ditada em vez de formatá-la.", "El modelo respondió a la pregunta dictada en vez de darle formato."),
        "The model rewrote far more than it was given.": ("O modelo escreveu muito mais do que recebeu.", "El modelo escribió mucho más de lo que recibió."),
        "The model dropped most of what you said.": ("O modelo cortou a maior parte do que você disse.", "El modelo eliminó la mayor parte de lo que dijiste."),
        "The model translated your dictation into another language.": ("O modelo traduziu o ditado para outro idioma.", "El modelo tradujo el dictado a otro idioma."),
        "Raw local transcript was delivered instead. Pick an instruction-following chat model in Settings.": ("A transcrição bruta foi entregue no lugar. Escolha um modelo de chat em Ajustes.", "Se entregó la transcripción en bruto. Elige un modelo de chat en Ajustes."),

        // Errors
        "Microphone access is required. Enable it in System Settings → Privacy & Security → Microphone.": ("É preciso acesso ao microfone. Ative em Ajustes do Sistema → Privacidade e Segurança → Microfone.", "Se necesita acceso al micrófono. Actívalo en Ajustes del Sistema → Privacidad y seguridad → Micrófono."),
        "The microphone recording could not start.": ("Não foi possível iniciar a gravação.", "No se pudo iniciar la grabación."),
        "whisper-cli is not installed or selected. Configure Local Whisper in Settings.": ("O whisper-cli não está instalado nem selecionado. Configure o Whisper local em Ajustes.", "whisper-cli no está instalado ni seleccionado. Configura el Whisper local en Ajustes."),
        "Select a local GGML Whisper model in Settings.": ("Escolha um modelo GGML do Whisper em Ajustes.", "Elige un modelo GGML de Whisper en Ajustes."),
        "The temporary recording is no longer available.": ("A gravação temporária não está mais disponível.", "La grabación temporal ya no está disponible."),
        "DonTypeless could not launch whisper-cli.": ("O DonTypeless não conseguiu abrir o whisper-cli.", "DonTypeless no pudo abrir whisper-cli."),
        "Local Whisper did not produce any text.": ("O Whisper local não gerou nenhum texto.", "El Whisper local no generó ningún texto."),
        "Local Whisper failed (exit code %d). Check the selected executable and model.": ("O Whisper local falhou (código %d). Confira o executável e o modelo escolhidos.", "El Whisper local falló (código %d). Revisa el ejecutable y el modelo elegidos."),
        "The provider returned an invalid model catalog.": ("O provedor devolveu um catálogo inválido.", "El proveedor devolvió un catálogo no válido."),
        "Could not update models (HTTP %d). Check the provider key.": ("Não foi possível atualizar os modelos (HTTP %d). Confira a chave do provedor.", "No se pudieron actualizar los modelos (HTTP %d). Revisa la clave del proveedor."),
        "Save a %@ key before updating the catalog.": ("Salve uma chave do %@ antes de atualizar o catálogo.", "Guarda una clave de %@ antes de actualizar el catálogo."),
        "Add a %@ formatting key in Settings first.": ("Primeiro adicione uma chave do %@ em Ajustes.", "Primero añade una clave de %@ en Ajustes."),
        "Choose a formatting model in Settings first.": ("Primeiro escolha um modelo de formatação em Ajustes.", "Primero elige un modelo de formato en Ajustes."),
        "The formatting service returned an invalid response.": ("O serviço de formatação devolveu uma resposta inválida.", "El servicio de formato devolvió una respuesta no válida."),
        "The provider replied with a body that is not valid JSON. The model ID may not exist on this provider.": ("O provedor respondeu com um JSON inválido. Talvez o ID do modelo não exista nele.", "El proveedor respondió con un JSON no válido. Puede que el ID del modelo no exista ahí."),
        "The provider returned no completion. Check that the model ID is exactly right, including any :free suffix.": ("O provedor não devolveu resposta. Confira se o ID do modelo está exato, incluindo o sufixo :free.", "El proveedor no devolvió respuesta. Revisa que el ID del modelo sea exacto, incluido el sufijo :free."),
        "Provider rejected the request: %@": ("O provedor recusou o pedido: %@", "El proveedor rechazó la solicitud: %@"),
        "The model refused to format this dictation: %@": ("O modelo se recusou a formatar este ditado: %@", "El modelo se negó a dar formato a este dictado: %@"),
        "The model hit its output limit before writing anything. Pick a model that does not emit hidden reasoning tokens.": ("O modelo atingiu o limite antes de escrever algo. Escolha um modelo sem raciocínio oculto.", "El modelo alcanzó el límite antes de escribir nada. Elige un modelo sin razonamiento oculto."),
        "The provider's content filter blocked the response.": ("O filtro de conteúdo do provedor bloqueou a resposta.", "El filtro de contenido del proveedor bloqueó la respuesta."),
        "The model returned an empty message. This usually means the model is too small or reasoning-only for this task.": ("O modelo devolveu uma mensagem vazia. Em geral, ele é pequeno demais ou só de raciocínio.", "El modelo devolvió un mensaje vacío. Suele ser demasiado pequeño o solo de razonamiento."),
        "Formatting API error %d: %@": ("Erro %d na API de formatação: %@", "Error %d en la API de formato: %@")
    ]
}
