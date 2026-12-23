--!strict
-- Números (ids) dos arquivos de som enviados ao Roblox. Passo a passo: docs/SOM.md.
-- Vazio = ainda não enviado: o jogo usa sons que já vêm com o Roblox e fica sem
-- música. Nunca invente um número: som de outra pessoa pode ser bloqueado.

return {
	efeitos = "", -- assets/audio/efeitos.ogg
	entrada = "", -- assets/audio/entrada.ogg
	acampamento = "", -- assets/audio/acampamento.ogg
	fase = "", -- assets/audio/fase.ogg
	chefe = "", -- assets/audio/chefe.ogg

	-- Para trocar um efeito só, sem mexer nos outros: nome do efeito -> número.
	-- Exemplo: avulsos = { pulo = "123456" }
	avulsos = {} :: { [string]: string },
}
