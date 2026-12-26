'use strict';
// Arquivo publico: nenhum numero nem lista do jogo mora aqui. Tudo vem de painel.abrir, depois do login.
// Esta tela so antecipa; quem decide e o banco. Texto sempre por textContent, nunca HTML.
(() => {
	const $ = (id) => document.getElementById(id)
	const agora = () => Math.floor(Date.now() / 1000)

	// ---------- desenho ----------
	function h(nome, props, ...filhos) {
		const e = document.createElement(nome)
		for (const [k, x] of Object.entries(props || {})) {
			if (x == null || x === false) continue
			if (k.startsWith('on')) e.addEventListener(k.slice(2), x)
			else if (k === 'class') e.className = x
			else if (k === 'value' || k === 'checked' || k === 'disabled') e[k] = x
			else e.setAttribute(k, x === true ? '' : x)
		}
		for (const f of filhos.flat(3)) if (f != null && f !== false) e.append(f)
		return e
	}
	const botao = (texto, onclick, props) => h('button', { class: 'capsula', type: 'button', onclick, ...props }, texto)
	const campo = (nome, el) => h('label', { class: 'campo' }, nome, el)
	const painel = (titulo, ...f) => h('section', { class: 'painel' }, h('h2', null, titulo), f)
	const NIVEL = { erro: ['bloqueia', 'Não pode publicar'], perigo: ['perigo', 'Perigo'], aviso: ['', 'Atenção'], bom: ['bom', 'Certo'] }
	const caixa = (nivel, ...texto) => h('div', { class: 'aviso ' + NIVEL[nivel][0] }, h('b', null, NIVEL[nivel][1]), texto)
	const escolher = (nome, valor, opcoes, mudar) => campo(nome, h('select', { 'data-foco': nome, onchange: (e) => mudar(e.target.value) },
		opcoes.map(([v, t]) => h('option', { value: v, selected: String(v) === String(valor ?? '') }, t))))
	function tabela(cabeca, linhas) {
		if (!linhas.length) return h('p', { class: 'fraco' }, 'Nada aqui.')
		return h('table', null, h('thead', null, h('tr', null, cabeca.map((t) => h('th', { scope: 'col' }, t)))),
			h('tbody', null, linhas.map((l) => h('tr', null, l.map((c, i) => h('td', { 'data-r': i ? cabeca[i] : null }, c))))))
	}
	function recado(texto, acao) { // com botao, fica ate a pessoa resolver
		$('recado').replaceChildren(h('div', { class: 'aviso ' + (acao ? '' : 'bom') }, texto, acao))
		clearTimeout(recado.t)
		if (!acao) recado.t = setTimeout(limparRecado, 7000)
	}
	function limparRecado() {
		$('recado').replaceChildren()
		if (avisouAberta) avisarAberta() // outro recado passou por cima deste
	}
	const recadoFirme = (texto) => recado(texto, botao('Entendi', () => { limparRecado(); document.querySelector('h1')?.focus() }))

	if (window.top !== window.self) { // o Pages nao deixa mandar `frame-ancestors`; dentro de moldura, nada abre
		$('app').append(h('p', null, 'Abra o painel direto no navegador, fora de outra página.'))
		return
	}

	// ---------- conversa com o Supabase ----------
	const GUARDA = 'rearia.sessao'
	class Falha extends Error { constructor(tipo, texto) { super(texto); this.tipo = tipo } }
	let S = null // { access, refresh, vence }
	let entrada = 0 // muda a cada entrada e saida: resposta atrasada de outra sessao nao vale
	let renovando = null
	try { S = JSON.parse(sessionStorage.getItem(GUARDA)) } catch { /* guardado estragado = sem sessao */ }
	let mexeu = S?.mexeu ?? Date.now() // ultima vez que alguem mexeu; vai junto da sessao para valer depois de recarregar

	const lerSessao = (d) => ({ access: d.access_token, refresh: d.refresh_token, vence: agora() + d.expires_in })
	function guardar(d) {
		S = lerSessao(d)
		sessionStorage.setItem(GUARDA, JSON.stringify({ ...S, mexeu }))
	}
	function esquecer() {
		S = null; D = null; doc = null; sujo = false; entrada++
		sessionStorage.removeItem(GUARDA)
		if ($('janela').open) $('janela').close()
		$('janela').replaceChildren()
	}
	function etapas() { // so escolhe a tela: quem confere a assinatura e o banco
		try {
			const meio = S.access.split('.')[1].replace(/-/g, '+').replace(/_/g, '/')
			return JSON.parse(atob(meio)).aal
		} catch { return null }
	}
	async function pedir(caminho, { metodo = 'POST', corpo, token, perfil } = {}) {
		const headers = { apikey: CONFIG.chave }
		if (corpo) headers['Content-Type'] = 'application/json'
		if (token) headers.Authorization = 'Bearer ' + token
		if (perfil) headers['Content-Profile'] = perfil
		let r, d
		try {
			r = await fetch(CONFIG.url + caminho, { method: metodo, headers, body: corpo && JSON.stringify(corpo), cache: 'no-store', credentials: 'omit', redirect: 'error', signal: AbortSignal.timeout(15000) })
			d = await r.text()
		} catch { throw new Falha('rede', 'Sem conexão com o Supabase. Confira a internet e tente de novo.') }
		try { d = JSON.parse(d) } catch { d = null }
		return { status: r.status, d, codigo: d?.error_code || d?.code }
	}
	function conferirFora(r) {
		if (r.status === 429) throw new Falha('limite', 'Muitas tentativas. Espere alguns minutos e tente de novo.')
		if (r.status >= 500) throw new Falha('fora', 'O Supabase não está respondendo agora. Tente de novo daqui a pouco.')
	}
	const saiu = () => new Falha('saiu', '')
	const temSessao = (r) => r.status === 200 && r.d?.access_token && r.d.refresh_token && r.d.expires_in > 0
	// A entrada caiu com mudancas na tela: ficam so na memoria desta aba, para devolver a mesma pessoa.
	let seguras = null // { quem, amb, id, base, doc }
	function segurar() {
		document.activeElement?.blur() // o valor ainda com o cursor entra no rascunho
		if (sujo) seguras = { quem: D.quem, amb, id: rascunho.id, base: rascunho.itens, doc }
		sujo = false
	}
	let incerto = null // pedido cuja resposta se perdeu: { duvida, id, fim }; `fim` le o banco de novo e diz o que houve
	const textoPreso = () => (incerto ? ' ' + incerto.duvida : '') + (seguras ? ' As mudanças que faltava guardar estão seguras nesta aba: não feche nem recarregue a página.' : '')
	function perdas() { // o que so existe na tela e nao volta depois de entrar de novo; chamar antes de sair
		document.activeElement?.blur() // o valor ainda com o cursor passa pela conferencia
		return (eventoMexido() ? ' O evento que estava aberto na tela não foi guardado.' : '')
			+ (D && ruins.size ? ' Um valor que não era número não foi guardado.' : '')
			+ ($('janela').open ? ' A janela que estava aberta se fechou, e o que estava escrito nela se perdeu.' : '')
	}
	function acabou() {
		const perdeu = perdas()
		segurar()
		esquecer()
		telaLogin('Sua sessão acabou. Entre de novo.' + perdeu + textoPreso())
		return saiu()
	}
	const trocar = (sessao) => pedir('/auth/v1/token?grant_type=refresh_token', { corpo: { refresh_token: sessao.refresh } })
	function renovar() { // a chave de renovar vale uma vez: uma troca por vez
		return renovando ??= (async () => {
			const velha = S
			const r = await trocar(velha)
			if (S !== velha) throw saiu()
			conferirFora(r)
			if (!temSessao(r)) throw acabou()
			guardar(r.d)
		})().finally(() => { renovando = null })
	}
	const VENCIDA = ['bad_jwt', 'session_not_found', 'session_expired', 'no_authorization']
	async function comSessao(caminho, opcoes) {
		const minha = entrada
		const viva = () => { if (!S || entrada !== minha) throw saiu() }
		const negou = (r) => r.status === 401 || (r.status === 403 && VENCIDA.includes(r.codigo))
		viva()
		if (S.vence - agora() < 60) { await renovar(); viva() }
		let r = await pedir(caminho, { ...opcoes, token: S.access })
		viva()
		if (negou(r)) {
			await renovar(); viva()
			r = await pedir(caminho, { ...opcoes, token: S.access }); viva()
			if (negou(r)) { abertas.push(S); encerrar(); throw acabou() } // renovou e foi negada: pode estar viva la
		}
		return r
	}
	async function rpc(nome, corpo) {
		const r = await comSessao('/rest/v1/rpc/' + nome, { corpo, perfil: 'painel' })
		if (['PGRST106', 'PGRST202'].includes(r.codigo)) throw new Falha('banco', 'O controle remoto ainda não foi criado no Supabase.')
		if (r.codigo === 'PGRST002') throw new Falha('fora', 'O Supabase atendeu, mas o banco de dados não respondeu agora. Tente de novo daqui a pouco. Se continuar, veja no painel do Supabase se o projeto está ativo.')
		if (r.status === 403) throw new Falha('acesso', 'Sem acesso.')
		conferirFora(r)
		if (r.status !== 200 || typeof r.d?.ok !== 'boolean') throw new Falha('torta', 'O banco respondeu de um jeito inesperado. Nada foi mudado na tela.')
		if (!r.d.ok) throw new Falha(r.d.motivo === 'sem acesso' ? 'acesso' : 'recusa', r.d.motivo === 'sem acesso' ? 'Sem acesso.' : String(r.d.motivo).replace(/^remoto: /, ''))
		return r.d
	}
	// Para o que nao se repete as cegas: sem resposta, o banco pode ter feito. Le de novo antes de deixar tentar.
	async function mudar(nome, corpo, duvida) {
		try { return await rpc(nome, corpo) } catch (e) {
			if (!['rede', 'fora', 'torta'].includes(e.tipo)) throw e
			incerto = duvida
			sujo = false; D = null
			if ($('janela').open) $('janela').close()
			telaEntrada('Conferindo no banco', h('p', { role: 'status' }, duvida.duvida))
			await abrir(duvida.id)
			throw saiu() // a tela ja contou o que houve
		}
	}

	// Trava o botao enquanto espera e mostra a falha no lugar certo.
	let abriu = null // ultimo botao da tela: o foco volta a ele quando a janela fecha
	async function fazer(botao, erro, tarefa) {
		if (botao.disabled) return
		if (!botao.closest('dialog')) abriu = botao
		const texto = botao.textContent, tinhaFoco = document.activeElement === botao
		botao.disabled = true
		botao.setAttribute('aria-busy', 'true')
		botao.textContent = $('ocupado').textContent = 'Aguarde...'
		erro.textContent = ''
		try { await tarefa() } catch (e) {
			if (e.tipo === 'saiu') return
			if (e.tipo === 'acesso' && D) { segurar(); D = null; if ($('janela').open) $('janela').close(); return telaSemAcesso() }
			if (!erro.isConnected) erro = $('erroRodape') || erro // a tela foi redesenhada durante a espera
			erro.textContent = e instanceof Falha ? e.message : 'Algo deu errado nesta tela. Recarregue a página.'
			if (!(e instanceof Falha)) console.error(e)
		} finally {
			botao.disabled = false
			botao.removeAttribute('aria-busy')
			botao.textContent = texto
			$('ocupado').textContent = ''
			if (tinhaFoco && botao.isConnected && document.activeElement === document.body) botao.focus()
			if (D && $('estado')) rodape()
		}
	}

	// ---------- entrada ----------
	const caixaErro = (texto) => h('p', { class: 'erro', role: 'alert' }, texto)
	function telaEntrada(titulo, ...conteudo) {
		document.body.className = ''
		const h1 = h('h1', { tabindex: -1 }, titulo)
		$('app').replaceChildren(h('main', { id: 'entrada' }, h('div', { class: 'painel' }, h('div', { id: 'marca' }, 'Re:Aria', h('small', null, 'Controle do jogo')), h1, conteudo)))
		h1.focus()
	}
	const botaoSair = () => botao('Sair', () => sair())
	function sair(voltaJa, aviso = '') { // voltaJa: vai entrar de novo em seguida, entao as mudancas ficam
		if (voltaJa) segurar()
		else {
			if (pendente() && !confirm('Há mudanças que não foram guardadas. Sair e perder?')) return
			seguras = incerto = null
		}
		const velha = S
		esquecer()
		telaLogin((aviso + textoPreso()).trim())
		if (velha) abertas.push(velha)
		return encerrar()
	}
	let abertas = [], avisouAberta = false, encerrando = null // saidas que o Supabase ainda nao confirmou
	async function encerrou(velha) {
		try {
			if (velha.vence - agora() < 60) {
				const r = await trocar(velha)
				if ([400, 401, 403, 404].includes(r.status)) return true // a sessao ja nao existe la
				if (!temSessao(r)) return false
				Object.assign(velha, lerSessao(r.d))
			}
			const r = await pedir('/auth/v1/logout?scope=local', { token: velha.access })
			return r.status < 400 || [401, 403, 404].includes(r.status)
		} catch { return false }
	}
	function encerrar() { // a tela ja saiu; aqui o Supabase encerra a sessao tambem. Uma rodada por vez
		return encerrando ??= (async () => {
			const tentei = new Set()
			for (let s; (s = abertas.find((x) => !tentei.has(x)));) {
				tentei.add(s)
				if (await encerrou(s)) abertas = abertas.filter((x) => x !== s)
			}
			if (abertas.length) avisarAberta()
			else if (avisouAberta) { avisouAberta = false; recado('Pronto: o Supabase confirmou a saída.') }
		})().finally(() => { encerrando = null })
	}
	function avisarAberta() {
		avisouAberta = true
		recado(S ? 'Uma entrada anterior sua pode continuar aberta no Supabase: ele não confirmou a saída.' : 'Você saiu desta aba, mas o Supabase não confirmou. A sessão pode continuar aberta lá.', botao('Encerrar de novo', (ev) => { ev.currentTarget.disabled = true; encerrar() }))
	}
	function telaLogin(aviso) {
		const erro = caixaErro(aviso)
		const email = h('input', { type: 'email', name: 'email', id: 'email', autocomplete: 'username', autocapitalize: 'none', spellcheck: 'false', required: true })
		const senha = h('input', { type: 'password', name: 'password', id: 'senha', autocomplete: 'current-password', required: true })
		const ir = h('button', { class: 'capsula principal', type: 'submit' }, 'Entrar')
		telaEntrada('Entrar', h('form', { method: 'post', onsubmit: (ev) => {
			ev.preventDefault()
			fazer(ir, erro, async () => {
				const r = await pedir('/auth/v1/token?grant_type=password', { corpo: { email: email.value.trim(), password: senha.value } })
				conferirFora(r)
				// uma frase so para todo motivo: nao conta se o e-mail existe
				if (!temSessao(r)) { senha.select(); throw new Falha('senha', 'E-mail ou senha não conferem.') }
				entrada++
				mexeu = Date.now()
				guardar(r.d)
				if (abertas.length) encerrar() // a saida anterior ficou sem confirmar
				await entrar()
			})
		} }, campo('E-mail', email), campo('Senha', senha), erro, ir), h('small', null, 'Só para quem cuida do jogo. Não há cadastro por aqui.'))
		if (!aviso) email.focus()
	}
	const seguir = async () => etapas() === 'aal2' ? abrir() : segundaEtapa()
	const entrar = () => seguir().catch((e) => { // ja ha sessao: a tela precisa de Sair, nunca do login de novo
		if (e.tipo !== 'saiu') telaEntrada('Não abriu', caixa('aviso', e instanceof Falha ? e.message : 'Algo deu errado. Tente de novo.'), botaoAbrir(), botaoSair())
	})
	async function celulares() {
		const r = await comSessao('/auth/v1/user', { metodo: 'GET' })
		conferirFora(r)
		if (r.status !== 200 || !r.d?.id) throw new Falha('torta', 'O Supabase respondeu de um jeito inesperado. Tente de novo.')
		return r.d.factors || []
	}
	async function conferirCodigo(fator, digitado) {
		const code = digitado.replace(/\D/g, '')
		if (code.length !== 6) throw new Falha('codigo', 'O código tem 6 números.')
		const minha = entrada
		const c = await comSessao(`/auth/v1/factors/${encodeURIComponent(fator)}/challenge`, { corpo: {} })
		conferirFora(c)
		if (c.status !== 200 || !c.d?.id) throw new Falha('codigo', 'Não deu para conferir agora. Tente de novo.')
		const r = await comSessao(`/auth/v1/factors/${encodeURIComponent(fator)}/verify`, { corpo: { challenge_id: c.d.id, code } })
		conferirFora(r)
		if (!temSessao(r)) throw new Falha('codigo', 'Código errado ou vencido. Espere o próximo no aplicativo e tente de novo.')
		if (entrada !== minha) throw saiu()
		guardar(r.d)
	}
	const campoCodigo = () => h('input', { name: 'codigo', inputmode: 'numeric', autocomplete: 'one-time-code', required: true })
	const escolheCelular = (lista) => lista.length > 1 && h('select', { name: 'celular' }, lista.map((f, i) => h('option', { value: f.id }, f.friendly_name || `Celular ${i + 1}`)))
	function formCodigo(lista, texto) {
		const erro = caixaErro(), codigo = campoCodigo(), qual = escolheCelular(lista)
		const ir = h('button', { class: 'capsula principal', type: 'submit' }, texto)
		return h('form', { method: 'post', onsubmit: (ev) => {
			ev.preventDefault()
			fazer(ir, erro, async () => {
				try { await conferirCodigo(qual ? qual.value : lista[0].id, codigo.value) } catch (e) { codigo.select(); throw e }
				if (etapas() !== 'aal2') throw new Falha('codigo', 'O Supabase não confirmou a segunda etapa.')
				await abrir()
			})
		} }, qual && campo('Qual celular', qual), campo('Código de 6 números', codigo), erro, ir)
	}
	async function segundaEtapa() {
		const lista = await celulares()
		const bons = lista.filter((f) => f.factor_type === 'totp' && f.status === 'verified')
		if (bons.length) return telaEntrada('Código do celular', h('p', null, 'Abra o aplicativo de códigos e digite o número que aparece para ReAria.'), formCodigo(bons, 'Confirmar'), botaoSair())
		const erro = caixaErro()
		telaEntrada('Proteger com o celular', h('p', null, 'Falta a segunda etapa. Você vai usar um aplicativo de códigos no celular, como Google Authenticator, Microsoft Authenticator ou o do seu gerenciador de senhas.'), erro,
			botao('Cadastrar meu celular', (ev) => fazer(ev.currentTarget, erro, () => cadastrar(lista)), { class: 'capsula principal' }), botaoSair())
	}
	async function cadastrar(lista) {
		// tentativa largada no meio ocupa lugar; so apaga as que nunca foram confirmadas
		for (const f of lista) if (f.factor_type === 'totp' && f.status === 'unverified') await comSessao('/auth/v1/factors/' + encodeURIComponent(f.id), { metodo: 'DELETE' })
		const r = await comSessao('/auth/v1/factors', { corpo: { factor_type: 'totp', friendly_name: 'Celular ' + new Date().toISOString().slice(0, 19), issuer: 'ReAria' } }) // sem dois-pontos: o formato do QR proibe
		conferirFora(r)
		const t = r.d?.totp
		if (r.status !== 200 || !r.d.id || !t?.qr_code || !t.secret) throw new Falha('cadastro', 'Não deu para cadastrar agora. Saia, entre de novo e tente outra vez.')
		telaEntrada('Cadastrar o celular',
			h('p', null, '1. No aplicativo de códigos, escolha adicionar conta e aponte a câmera para o quadro. A conta aparece como ReAria.'),
			h('p', { class: 'fraco' }, 'Tem outro aparelho? Aponte os dois para este mesmo quadro agora: o segundo fica de reserva se você perder o primeiro.'),
			h('img', { class: 'qr', width: 220, height: 220, alt: 'Quadro QR para o aplicativo de códigos. Se não puder ler, use a chave escrita abaixo.', src: 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(t.qr_code) }),
			String(t.uri).startsWith('otpauth://') && h('a', { class: 'capsula', href: t.uri }, 'Está no celular? Abrir no aplicativo'),
			h('details', null, h('summary', null, 'Digitar a chave à mão'), h('p', { class: 'codigo' }, t.secret), h('small', null, 'Não mostre nem mande esta chave a ninguém.')),
			h('p', null, '2. Digite o código que o aplicativo mostrar.'), formCodigo([{ id: r.d.id }], 'Confirmar celular'), botaoSair())
	}

	// ---------- abrir ----------
	const AMBIENTES = { teste: ['TESTE', 'só quem testa vê'], desenvolvimento: ['ESTÚDIO', 'só no Roblox Studio'], producao: ['PRODUÇÃO', 'jogadores de verdade'] }
	let amb = 'teste', D = null, doc = null, rascunho = null, sujo = false, tela = 'visao', filtro = {}, horas = 2, ruins = new Set(), editando = null
	const LISTAS = ['no_ar', 'rascunhos', 'versoes', 'servidores', 'retornos', 'tentativas', 'catalogo', 'seletores']

	const textoSemAcesso = () => [h('p', null, 'O banco não liberou esta entrada.'), h('p', { class: 'fraco' }, 'Todo celular novo precisa ser aprovado no banco antes do primeiro uso. A sessão também vence depois de 12 horas: nesse caso, saia e entre de novo.')]
	const telaSemAcesso = () => telaEntrada('Sem acesso', textoSemAcesso(), textoPreso() && [caixa('aviso', textoPreso().trim()), botao('Entrar de novo', () => sair(true))], botaoAbrir(), botaoSair())
	function botaoAbrir() {
		const erro = caixaErro()
		return [erro, botao('Tentar de novo', (ev) => fazer(ev.currentTarget, erro, seguir), { class: 'capsula principal' })]
	}
	async function abrir(id) {
		let d
		try {
			d = await rpc('abrir', { p_ambiente: amb })
			if (!d.ambiente || LISTAS.some((k) => !Array.isArray(d[k]))) throw new Falha('torta', 'O banco respondeu de um jeito inesperado.')
		} catch (e) {
			if (e.tipo === 'saiu') throw e
			D = null
			if (!(e instanceof Falha)) throw e
			const antes = $('app').querySelector('h1')?.textContent
			if (e.tipo === 'banco') telaSemBanco(e.message)
			else if (e.tipo === 'acesso') telaSemAcesso()
			else telaEntrada('Não abriu', caixa('aviso', e.message + textoPreso()), botaoAbrir(), botaoSair())
			if ($('app').querySelector('h1').textContent === antes) recado(`Tentei de novo às ${new Date().toLocaleTimeString('pt-BR')}. Continua igual.`)
			return
		}
		D = d
		const q = incerto, s = seguras, meu = s && s.quem === d.quem && s.amb === amb && d.papel === 'dono' && d.rascunhos.find((r) => r.id === s.id)
		seguras = incerto = null
		usar(meu || d.rascunhos.find((r) => r.id === id) || d.rascunhos[0])
		if (meu && !diferenca(meu.itens, s.base).length) { doc = s.doc; sujo = true }
		desenhar(true)
		if (q) recadoFirme(q.fim(d))
		else if (s) recado(sujo ? 'As mudanças que faltava guardar voltaram. Confira e guarde.' : 'As mudanças que faltava guardar se perderam: o rascunho mudou ou não é mais seu para editar.')
	}
	function usar(r) {
		rascunho = r || null
		doc = structuredClone(r ? r.itens : D.no_ar)
		sujo = false; editando = null
	}
	function cabecalho(meio) {
		document.body.className = amb
		return h('header', { id: 'faixa' }, h('div', { class: 'onde' }, AMBIENTES[amb][0], h('small', null, AMBIENTES[amb][1])), meio, h('button', { class: 'capsula', id: 'sair', type: 'button', onclick: () => sair() }, 'Sair'))
	}
	function telaSemBanco(motivo) {
		const h1 = h('h1', { tabindex: -1 }, 'Banco ainda não ligado')
		$('app').replaceChildren(cabecalho(), h('div', { id: 'corpo' }, h('div', null, h('div', { id: 'marca' }, 'Re:Aria', h('small', null, 'Controle do jogo'))), h('main', null, h1,
			painel('O que isso quer dizer', h('p', null, motivo), h('p', null, 'Seu login funcionou. Não há valores para mostrar, e nada pode ser guardado nem publicado. O jogo segue com os números dele.'), botaoAbrir()))),
		h('div', { id: 'rodape' }, h('div', { class: 'fila' }, h('span', { class: 'texto' }, 'Desligado até o banco existir.'), botao('Guardar no rascunho', null, { class: 'capsula fim', disabled: true }), botao('Conferir e publicar', null, { class: 'capsula principal', disabled: true }))))
		medirBarras()
		h1.focus()
	}
	// O campo em foco nunca para atras das barras fixas; a altura delas muda com a largura e com o texto.
	const vigia = new ResizeObserver(() => {
		for (const [id, lado] of [['faixa', 'scrollPaddingTop'], ['rodape', 'scrollPaddingBottom']]) {
			const e = $(id)
			document.documentElement.style[lado] = e ? (getComputedStyle(e).position === 'static' ? 0 : e.offsetHeight) + 24 + 'px' : ''
		}
	})
	function medirBarras() {
		vigia.disconnect()
		vigia.observe($('faixa')); vigia.observe($('rodape'))
	}

	// ---------- valores: a pessoa ve "1,5x", o jogo guarda 1500 ----------
	const UN = { mil: [1000, 'x'], ppm: [10000, '%'], ms: [1000, ' s'], n: [1, ''], on: [1, ''] }
	const unidade = (k) => k.startsWith('flag.') ? 'on' : (k.match(/_(mil|ppm|ms|n|on)(?=$|[.@])/) || [])[1] || 'n'
	const num = (v) => v.toLocaleString('pt-BR', { maximumFractionDigits: 4 })
	const mostrar = (k, v) => v == null ? 'varia' : unidade(k) === 'on' ? (v ? 'Ligado' : 'Desligado') : num(v / UN[unidade(k)][0]) + UN[unidade(k)][1]
	function ler(un, texto) { // aceita 1,5 e 1.5; devolve inteiro ou NaN
		let t = texto.trim().replace(/[x%s ]+$/i, '')
		t = t.includes(',') ? t.replace(/\./g, '').replace(',', '.') : /^\d{1,3}(\.\d{3})+$/.test(t) && un === 'n' ? t.replace(/\./g, '') : t
		if (!/^\d+(\.\d+)?$/.test(t)) return NaN
		const bruto = Number(t) * UN[un][0], inteiro = Math.round(bruto)
		return Math.abs(bruto - inteiro) < 1e-6 ? inteiro : NaN
	}
	// `nome` ainda nao existe no catalogo nem nos seletores do banco; sem ele, aparece a chave
	const nome = (k) => D?.catalogo.find((c) => c.chave === k)?.nome || k.replace(/^flag\./, '').replace(/_(mil|ppm|ms|n|on)(?=$|[.@])/g, '').replace(/[._]/g, ' ').replace('@', ', ')
	const norma = (o) => JSON.stringify(o, (_, v) => v && typeof v === 'object' && !Array.isArray(v) ? Object.fromEntries(Object.entries(v).sort(([a], [b]) => a < b ? -1 : 1)) : v)
	const falar = (alvo) => Object.entries(alvo).map(([s, v]) => `${s}: ${nomeValor(s, v)}`).join(', ') || 'o jogo inteiro'
	const nomeValor = (s, v) => D?.seletores.find((x) => x.seletor === s && x.valor === String(v))?.nome || v
	function lugar(onde) { // o banco escreve 'chave {alvo}'
		const [, k, alvo] = onde.match(/^(\S+) (\{.*\})$/) || []
		try { return k ? `${nome(k)} (${falar(JSON.parse(alvo))})` : onde } catch { return onde }
	}
	const data = (x) => new Date(typeof x === 'number' ? x * 1000 : x).toLocaleString('pt-BR', { dateStyle: 'short', timeStyle: 'short' })
	const resumo = (tipo, k, d) => !d ? (tipo === 'evento' ? 'não existe' : 'sem regra') : tipo !== 'evento' ? mostrar(k, d.valor) + (d.ate ? `, até ${data(d.ate)}` : '')
		: `${d.nome}${d.ativo ? '' : ' (desligado)'}: ${data(d.inicio)} até ${data(d.fim)}; ${Object.entries(d.fatores).map(([c, v]) => `${nome(c)} ${num(v / 1000)}x`).join(', ')}`
	const tabelaMudancas = (lista) => tabela(['O que', 'Antes', 'Depois'], lista.map((m) => [
		[h('h3', null, m.tipo === 'evento' ? 'Evento ' + m.chave : nome(m.chave)), h('small', null, m.tipo === 'evento' ? '' : falar(m.alvo))], resumo(m.tipo, m.chave, m.antes), resumo(m.tipo, m.chave, m.depois)]))
	const idItem = (i) => `${i.tipo}|${i.chave}|${norma(i.alvo)}`
	function diferenca(a, b) {
		const antes = new Map(a.map((i) => [idItem(i), i])), depois = new Map(b.map((i) => [idItem(i), i]))
		return [...new Set([...antes.keys(), ...depois.keys()])].filter((k) => norma(antes.get(k)?.dado) !== norma(depois.get(k)?.dado))
			.map((k) => ({ ...(antes.get(k) || depois.get(k)), antes: antes.get(k)?.dado, depois: depois.get(k)?.dado }))
	}
	const PESO = { mundo: 4, fase: 8, dificuldade: 16, personagem: 32, papel: 64, especie: 128, servidor: 256 } // CONTRATO, secao 6
	const seletor = (s) => D.seletores.filter((x) => x.seletor === s).map((x) => x.valor)
	const converte = (s, v) => ['mundo', 'dificuldade'].includes(s) ? Number(v) : v
	function vence(itens, chave, alvo) { // a regra mais especifica que alcanca este alvo
		const mundos = seletor('mundo')
		const aqui = mundos.length === 1 ? { mundo: Number(mundos[0]), ...alvo } : alvo
		const peso = (i) => Object.keys(i.alvo).reduce((s, k) => s + PESO[k], 0)
		return itens.filter((i) => i.chave === chave && i.tipo !== 'evento' && Object.entries(i.alvo).every(([s, v]) => aqui[s] === v)).sort((a, b) => peso(b) - peso(a))[0]
	}
	function limites(c, alvo) {
		const casos = !c.casos ? [] : c.casos_de in alvo ? [c.casos[alvo[c.casos_de]]].filter(Boolean) : Object.values(c.casos)
		if (!casos.length) return { min: c.minimo, max: c.maximo, padrao: c.padrao }
		return { min: Math.max(...casos.map((x) => x[0])), max: Math.min(...casos.map((x) => x[1])), padrao: c.casos_de in alvo ? casos[0][2] : c.padrao }
	}

	// ---------- telas ----------
	const DE = (k) => /^(xp|progresso|inimigo\.xp)/.test(k) ? 'xp' : /^(luta|grupo)\./.test(k) ? 'dif' : /^heroi\./.test(k) ? 'heroi' : /^inimigo\./.test(k) ? 'inim'
		: /^(economia|forja|mascote\.fusao)/.test(k) ? 'eco' : /^item\./.test(k) ? 'equip' : /^mascote\./.test(k) ? 'pet' : /^flag\./.test(k) ? 'flag' : 'outros'
	const TELAS = [['visao', 'Visão geral'], ['xp', 'Progressão e XP'], ['dif', 'Dificuldade'], ['heroi', 'Personagens'], ['inim', 'Monstros e chefes'], ['eco', 'Economia'], ['equip', 'Equipamentos'], ['pet', 'Mascotes'], ['outros', 'Outros valores'], ['evento', 'Eventos'], ['servidor', 'Servidores'], ['flag', 'Liga e desliga'], ['hist', 'Histórico']]
	const podeMudar = () => D.papel === 'dono'
	const podeEditar = () => podeMudar() && rascunho != null
	const noAr = () => D.versoes.find((v) => v.id === D.ambiente.ativa)
	const retrato = (f) => JSON.stringify([...new FormData(f)])
	let eventoAntes = ''
	const eventoMexido = () => { const f = $('formEvento'); return f != null && retrato(f) !== eventoAntes }
	let noMeio = false // valor digitado, com o cursor ainda no campo
	const digitando = () => noMeio || ruins.size > 0 || eventoMexido() // so existe na tela: some ate ao trocar de tela
	const pendente = () => sujo || seguras != null || (D != null && digitando())
	const largar = () => (!sujo && !digitando()) || confirm('Há mudanças que não foram guardadas. Continuar e perder?')
	const largarTela = () => !digitando() || confirm('O que você digitou aqui ainda não entrou no rascunho. Continuar e perder?')

	function desenhar(focarTitulo) {
		const foco = document.activeElement?.dataset?.foco
		ruins.clear(); noMeio = false
		const temOutros = D.catalogo.some((c) => DE(c.chave) === 'outros')
		const h1 = h('h1', { tabindex: -1 }, TELAS.find((t) => t[0] === tela)[1])
		const conteudo = tela === 'visao' ? telaVisao() : tela === 'evento' ? telaEventos() : tela === 'servidor' ? telaServidores() : tela === 'hist' ? telaHistorico() : telaValores()
		const menu = h('nav', { id: 'telas', 'aria-label': 'Telas' }, TELAS.filter((t) => t[0] !== 'outros' || temOutros).map(([id, t]) => h('button', { type: 'button', 'aria-current': id === tela ? 'page' : null, onclick: () => { if (!largarTela()) return; tela = id; editando = null; desenhar(true) } }, t)))
		const abre = h('button', { id: 'menu', class: 'capsula', type: 'button', 'aria-expanded': 'false', 'aria-controls': 'telas', onclick: () => abre.setAttribute('aria-expanded', String(menu.classList.toggle('aberto'))) }, 'Telas: ' + h1.textContent)
		$('app').replaceChildren(
			cabecalho(h('div', { class: 'troca', role: 'group', 'aria-label': 'Ambiente' }, Object.entries(AMBIENTES).map(([id, [t]]) => h('button', { type: 'button', 'aria-pressed': String(id === amb), onclick: (ev) => {
				if (id === amb || !largar()) return
				amb = id; filtro = {}; sujo = false; ruins.clear()
				fazer(ev.currentTarget, $('erroRodape'), () => abrir())
			} }, t)))),
			h('div', { id: 'corpo' }, h('div', null, h('div', { id: 'marca' }, 'Re:Aria', h('small', null, 'Controle do jogo')), abre, menu), h('main', null, h1, conteudo)),
			h('div', { id: 'rodape' }, h('div', { class: 'fila' }, h('span', { class: 'texto', id: 'estado' }), h('p', { class: 'erro', role: 'alert', id: 'erroRodape' }),
				rascunho ? [botao('Guardar no rascunho', (ev) => fazer(ev.currentTarget, $('erroRodape'), async () => { await salvar(); recado('Guardado no rascunho. Ainda não vale no jogo.') }), { class: 'capsula fim', id: 'guardar' }),
					botao('Conferir e publicar', (ev) => fazer(ev.currentTarget, $('erroRodape'), conferir), { class: 'capsula principal', disabled: !podeMudar() })]
					: botao('Abrir rascunho', () => novoRascunho('Abrir rascunho', 'Copia o que está no ar. Nada muda no jogo até publicar.'), { class: 'capsula principal fim', disabled: !podeMudar() }))))
		if ($('formEvento')) eventoAntes = retrato($('formEvento'))
		rodape(); medirBarras()
		if (focarTitulo) h1.focus()
		else if (foco) document.querySelector(`[data-foco="${CSS.escape(foco)}"]`)?.focus()
	}
	function rodape() {
		const n = rascunho ? diferenca(D.no_ar, doc).length : 0
		$('estado').textContent = !podeMudar() ? 'Você pode ver, mas não mudar.' : !rascunho ? 'Para mudar algo, abra um rascunho.' : `${n} ${n === 1 ? 'diferença' : 'diferenças'} em relação ao que está no ar${sujo || noMeio ? '. Há mudanças sem guardar.' : '.'}`
		if ($('guardar')) $('guardar').disabled = !(sujo || noMeio) || !podeMudar()
	}
	function mudou() { sujo = true; rodape() }

	function regra(c, alvo, valor) { // valor nulo = tirar a regra deste alvo
		const t = norma(alvo), aqui = (k) => (i) => i.tipo !== 'evento' && i.chave === k && norma(i.alvo) === t
		// as do mesmo grupo (raridades) vao juntas no mesmo alvo; o banco exige
		const juntas = c.grupo ? D.catalogo.filter((x) => x.grupo === c.grupo) : [c]
		for (const x of juntas) {
			const antes = doc.find(aqui(x.chave)), v = valor == null ? null : x === c ? valor : antes ? antes.dado.valor : vence(doc, x.chave, alvo)?.dado.valor ?? limites(x, alvo).padrao
			doc = doc.filter((i) => i !== antes)
			if (v != null) doc.push({ tipo: x.chave.startsWith('flag.') ? 'flag' : 'linha', chave: x.chave, alvo, dado: { valor: v, ...(alvo.servidor && { ate: antes?.dado.ate ?? agora() + horas * 3600 }) } })
		}
		mudou()
	}
	function linhaValor(c, refazer) {
		const alvo = { ...filtro }, un = unidade(c.chave), sobra = Object.keys(alvo).filter((s) => s !== 'servidor' && !c.alvos.includes(s))
		const falta = c.exige_um.length > 0 && !c.exige_um.some((s) => s in alvo), lim = limites(c, alvo), fixo = c.minimo === c.maximo
		const a = vence(D.no_ar, c.chave, alvo), b = vence(doc, c.chave, alvo), exata = doc.find((i) => i.tipo !== 'evento' && i.chave === c.chave && norma(i.alvo) === norma(alvo))
		const origem = (i) => i ? (norma(i.alvo) === norma(alvo) ? 'regra daqui' : 'vem de ' + falar(i.alvo)) : 'de fábrica'
		const outras = doc.filter((i) => i.tipo !== 'evento' && i.chave === c.chave && i !== exata)
		const vb = b ? b.dado.valor : lim.padrao, erro = h('div', { class: 'erro', role: 'alert' })
		const ruim = (texto, alvoEl) => { erro.textContent = texto; if (texto) alvoEl.setAttribute('aria-invalid', 'true'); else alvoEl.removeAttribute('aria-invalid') }
		const rotulo = `${nome(c.chave)}, valor novo`
		let entra
		if (sobra.length) entra = h('small', null, 'Não aceita filtro de ' + sobra.join(' nem de ') + '.')
		else if (falta) entra = h('small', null, 'Escolha ' + c.exige_um.join(' ou ') + ' no filtro.')
		else if (fixo) entra = h('small', null, 'Travado')
		else if (!podeEditar()) entra = h('small', null, podeMudar() ? 'Abra um rascunho para mudar.' : 'Só leitura')
		else if (un === 'on') entra = h('select', { 'aria-label': rotulo, 'data-foco': c.chave, onchange: (e) => { regra(c, alvo, e.target.value === '' ? null : Number(e.target.value)); refazer(c) } },
			[['', 'Sem regra aqui'], [1, 'Ligado'], [0, 'Desligado']].map(([v, t]) => h('option', { value: v, selected: String(v) === String(exata?.dado.valor ?? '') }, t)))
		else {
			const era = exata ? num(exata.dado.valor / UN[un][0]) : ''
			entra = h('input', { type: 'text', inputmode: 'decimal', autocomplete: 'off', 'aria-label': rotulo, 'data-foco': c.chave, value: era, oninput: (e) => { noMeio = e.target.value !== era; rodape() }, onchange: (e) => {
				noMeio = false
				const t = e.target.value.trim(), v = t ? ler(un, t) : null
				if (Number.isNaN(v)) { ruins.add(c.chave); return ruim('Escreva um número, como 1,5.', e.target) }
				ruins.delete(c.chave)
				regra(c, alvo, v)
				refazer(c)
			} })
			if (exata && (vb < lim.min || vb > lim.max || vb % c.passo)) ruim(`Fora do limite: de ${mostrar(c.chave, lim.min)} a ${mostrar(c.chave, lim.max)}${c.passo > 1 ? `, de ${mostrar(c.chave, c.passo)} em ${mostrar(c.chave, c.passo)}` : ''}.`, entra)
			else if (exata && c.grupo) {
				const soma = D.catalogo.filter((x) => x.grupo === c.grupo).reduce((s, x) => s + (vence(doc, x.chave, alvo)?.dado.valor ?? limites(x, alvo).padrao ?? 0), 0)
				if (soma !== c.grupo_soma) ruim(`As chances juntas somam ${num(soma / 10000)}%. Precisam somar ${num(c.grupo_soma / 10000)}%.`, entra)
			}
			entra = h('div', { class: 'comun' }, entra, UN[un][1].trim())
		}
		return h('tr', { class: a?.dado.valor !== b?.dado.valor ? 'mudou' : null },
			h('td', null, h('h3', null, nome(c.chave)), h('small', null, c.chave, fixo ? '' : `; aceita de ${mostrar(c.chave, lim.min)} a ${mostrar(c.chave, lim.max)}`, c.reforcada ? '; pede confirmação' : ''),
				outras.length > 0 && h('details', null, h('summary', null, `Outras regras (${outras.length})`), outras.map((i) => h('small', { class: 'origem' }, `${falar(i.alvo)}: ${resumo(i.tipo, i.chave, i.dado)}`)))),
			h('td', { 'data-r': 'No ar agora' }, sobra.length || falta ? '-' : [h('strong', null, mostrar(c.chave, a ? a.dado.valor : lim.padrao)), h('span', { class: 'origem' }, origem(a))]),
			h('td', { 'data-r': 'Regra nova aqui (vazio = nenhuma)' }, entra, erro),
			h('td', { 'data-r': 'Vai valer' }, sobra.length || falta ? '-' : [h('strong', null, mostrar(c.chave, vb)), h('span', { class: 'origem' }, origem(b))]))
	}
	function telaValores() {
		const meus = D.catalogo.filter((c) => DE(c.chave) === tela).sort((a, b) => a.chave.localeCompare(b.chave, 'pt', { numeric: true }))
		const aceitos = Object.keys(PESO).filter((s) => s !== 'servidor' && meus.some((c) => c.alvos.includes(s)))
		for (const s of Object.keys(filtro)) if (s !== 'servidor' && !aceitos.includes(s)) delete filtro[s]
		const mudar = (s) => (v) => {
			if (!largarTela()) return desenhar()
			if (v === '') delete filtro[s]; else filtro[s] = converte(s, v)
			desenhar()
		}
		const linhas = new Map(), corpo = h('tbody')
		const refazer = (c) => { // troca so as linhas afetadas, para nao perder o lugar do teclado
			for (const x of c.grupo ? meus.filter((y) => y.grupo === c.grupo) : [c]) {
				const nova = linhaValor(x, refazer), velha = linhas.get(x.chave)
				setTimeout(() => {
					const foco = velha.contains(document.activeElement)
					velha.replaceWith(nova)
					if (foco) nova.querySelector('[data-foco]')?.focus()
				})
				linhas.set(x.chave, nova)
			}
		}
		for (const c of meus) { const l = linhaValor(c, refazer); linhas.set(c.chave, l); corpo.append(l) }
		return [painel('Onde vai valer', h('div', { class: 'filtros' }, aceitos.map((s) => escolher(s[0].toUpperCase() + s.slice(1), filtro[s], [['', 'Todos'], ...seletor(s).map((v) => [v, nomeValor(s, v)])], mudar(s))),
			escolher('Servidor', filtro.servidor, [['', 'Todos'], ...D.servidores.map((s) => [s.servidor, `${s.servidor} (versão ${s.v})`])], mudar('servidor')),
			filtro.servidor && escolher('Regra nova termina em', horas, [[2, '2 horas'], [24, '1 dia'], [167, '7 dias']], (v) => { horas = Number(v) })),
			h('p', { class: 'alvo' }, 'Você está mudando: ', h('b', null, falar(filtro)), '. A regra mais específica vence a mais geral; elas não se somam.')),
		painel('Valores', meus.length ? h('table', { class: 'valores' }, h('thead', null, h('tr', null, ['Valor', 'No ar agora', 'Regra nova aqui (vazio = nenhuma)', 'Vai valer'].map((t) => h('th', { scope: 'col' }, t)))), corpo) : h('p', null, 'O catálogo do banco não tem nada desta tela.'))]
	}
	function telaVisao() {
		const v = noAr(), dif = rascunho ? diferenca(D.no_ar, doc) : [], ret = D.retornos.filter((r) => r.no_ar)
		const evs = D.no_ar.filter((i) => i.tipo === 'evento' && i.dado.ativo && i.dado.fim > agora())
		return [painel('No ar', h('p', null, v ? `Versão ${v.numero}: ${v.motivo}` : 'Nada publicado. O jogo usa os valores de fábrica.'), v && h('small', null, `${data(v.publicado_em)}, por ${v.publicado_por}`),
			ret.map((r) => h('p', null, 'Resposta do jogo: ', h('b', null, r.estado), r.codigo ? ` (${r.codigo})` : '')),
			evs.map((e) => h('p', null, 'Evento: ' + resumo('evento', '', e.dado))),
			h('details', null, h('summary', null, `Diferente do valor de fábrica (${D.no_ar.length})`), tabelaMudancas(D.no_ar.map((i) => ({ ...i, depois: i.dado }))))),
		painel('Rascunho', D.rascunhos.length > 1 && escolher('Qual rascunho', rascunho.id, D.rascunhos.map((r) => [r.id, `${r.id}: ${r.motivo}`]), (id) => { if (largar()) usar(D.rascunhos.find((r) => r.id === Number(id))); desenhar() }),
			rascunho ? [h('p', null, rascunho.motivo), h('small', null, `Número ${rascunho.id}, por ${rascunho.criado_por}. Nada disto vale ainda.`), tabelaMudancas(dif), h('div', { class: 'fila' }, botao('Descartar rascunho', (ev) => { if (confirm('Descartar este rascunho?')) fazer(ev.currentTarget, $('erroRodape'), async () => { const id = rascunho.id; await mudar('descartar', { p_versao: id }, { id, duvida: 'Não sei se o rascunho foi descartado: a resposta do banco se perdeu.', fim: (d) => 'Conferi no banco: o rascunho ' + (d.rascunhos.some((r) => r.id === id) ? 'continua aqui. Pode tentar de novo.' : 'foi descartado.') }); sujo = false; await abrir(); recado('Rascunho descartado.') }) }, { disabled: !podeMudar() }))]
				: h('p', null, 'Nenhum aberto.')),
		amb === 'producao' && painel('Trazer do teste', h('p', null, 'Cria um rascunho com o que está no ar no teste. Não publica.'), h('div', { class: 'fila' }, botao('Trazer do teste', (ev) => fazer(ev.currentTarget, $('erroRodape'), async () => {
			const t = await rpc('abrir', { p_ambiente: 'teste' })
			if (!t.ambiente.ativa) throw new Falha('recusa', 'Não há nada publicado no teste.')
			novoRascunho('Trazer do teste', 'Traz os valores publicados no teste.', t.ambiente.ativa)
		}), { disabled: !podeMudar() }))),
		painel('Entradas e pedidos recusados, 7 dias', tabela(['Dia', 'Onde', 'Motivo', 'Vezes'], D.tentativas.map((t) => [t.dia, t.porta, t.motivo, num(t.vezes)])), h('small', null, `Você entrou como ${D.quem} (${D.papel}).`))]
	}
	function telaServidores() {
		return [painel('Servidores vistos nas últimas 2 horas', h('p', { class: 'fraco' }, 'Um servidor só aparece depois que uma partida termina nele.'), tabela(['Servidor', 'Versão em uso', 'Visto'], D.servidores.map((s) => [s.servidor, [`Versão ${s.v} `, s.v !== D.ambiente.ultimo && h('span', { class: 'selo logo' }, 'atrasado')], data(s.visto_em)]))),
			painel('O que o jogo respondeu', h('p', { class: 'fraco' }, 'Publicada não quer dizer em uso: o servidor do jogo confere de novo e pode recusar.'), tabela(['Versão', 'Resposta', 'Código', 'Quando'], D.retornos.map((r) => [`${r.numero}${r.no_ar ? ' (no ar)' : ''}`, r.estado, r.codigo || '-', r.visto_brasilia ? String(r.visto_brasilia).replace('T', ' ').slice(0, 16) : '-']))),
			painel('Freio de emergência', h('p', null, 'Se você não confia nem no Supabase: apague a chave de produção no painel do Roblox e reinicie os servidores. O jogo volta aos valores de fábrica. Quem joga sozinho perde a partida em curso.'))]
	}
	function telaHistorico() {
		const erro = caixaErro(), saida = h('div'), ops = D.versoes.map((v) => [v.id, `Versão ${v.numero}: ${v.motivo}`])
		let antes = D.versoes[1]?.id ?? D.versoes[0]?.id, depois = D.versoes[0]?.id
		return [painel('Versões publicadas', h('p', { class: 'fraco' }, 'Restaurar cria um rascunho com os valores antigos. O histórico não some, e o que as pessoas já ganharam continua com elas.'),
			D.versoes.length ? D.versoes.map((v) => h('div', { class: 'cartao' }, h('div', { class: 'fila' }, h('h3', null, 'Versão ' + v.numero), v.id === D.ambiente.ativa && h('span', { class: 'selo vivo' }, 'No ar'), botao('Restaurar', () => novoRascunho('Restaurar a versão ' + v.numero, 'Volta aos valores daquela versão.', v.id, `Voltar para a versão ${v.numero}`), { class: 'capsula fim', disabled: !podeMudar() || v.id === D.ambiente.ativa, 'aria-label': 'Restaurar a versão ' + v.numero })), h('p', null, v.motivo), h('small', null, `${data(v.publicado_em)}, por ${v.publicado_por}`))) : h('p', null, 'Nada publicado ainda.'),
			h('div', { class: 'fila' }, botao('Voltar tudo ao de fábrica', () => novoRascunho('Voltar ao de fábrica', 'Cria um rascunho vazio: sem regras, sem eventos e sem nada desligado.', 0, 'Voltar ao de fábrica'), { disabled: !podeMudar() }))),
		D.versoes.length > 1 && painel('Comparar duas versões', h('div', { class: 'filtros' }, escolher('Antes', antes, ops, (v) => { antes = Number(v) }), escolher('Depois', depois, ops, (v) => { depois = Number(v) })), erro,
			h('div', { class: 'fila' }, botao('Comparar', (ev) => fazer(ev.currentTarget, erro, async () => { saida.replaceChildren(tabelaMudancas((await rpc('comparar', { p_antes: antes, p_depois: depois })).mudancas)) }))), saida)]
	}

	// ---------- eventos ----------
	const MARCAS = { mundos: 'mundo', fases: 'fase', dificuldades: 'dificuldade', desafios: 'desafio' }
	function abrirForm(qual) {
		if (!largarTela()) return
		editando = qual; desenhar(); $('formEvento').querySelector('input').focus()
	}
	function telaEventos() {
		const lista = doc.filter((i) => i.tipo === 'evento')
		return [painel('Eventos', h('p', { class: 'fraco' }, `Horários no fuso deste aparelho (${Intl.DateTimeFormat().resolvedOptions().timeZone}). O jogo usa o relógio do servidor.`),
			lista.length ? lista.map((i) => h('div', { class: 'cartao' }, h('div', { class: 'fila' }, h('h3', null, i.dado.nome), h('span', { class: 'selo ' + (i.dado.ativo ? 'vivo' : 'fora') }, i.dado.ativo ? 'Ligado' : 'Desligado'), botao('Editar', () => abrirForm(i), { class: 'capsula fim', disabled: !podeEditar(), 'aria-label': 'Editar ' + i.dado.nome })), h('p', null, i.dado.descricao), h('small', null, resumo('evento', '', i.dado)))) : h('p', null, 'Nenhum evento.'),
			h('div', { class: 'fila' }, botao('Criar evento', () => abrirForm('novo'), { class: 'capsula principal', disabled: !podeEditar() }), !podeEditar() && h('small', null, podeMudar() ? 'Abra um rascunho para mudar.' : 'Só leitura.'))),
		editando && formEvento()]
	}
	function formEvento() {
		const novo = editando === 'novo', hora = Math.floor(agora() / 3600) * 3600
		const e = novo ? { nome: '', descricao: '', inicio: hora + 86400, fim: hora + 3 * 86400, ativo: true, prioridade: 10, combina: 'sozinho', autor: D.quem, mundos: [], fases: [], dificuldades: [], desafios: [], fatores: {} } : editando.dado
		const local = (s) => { const d = new Date(s * 1000); return new Date(d - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16) }
		const fatores = D.catalogo.filter((c) => c.evento_teto), erro = caixaErro()
		const fechar = () => { editando = null; desenhar(true) }
		const tirar = () => { doc = doc.filter((i) => i !== editando) }
		return h('form', { class: 'painel', id: 'formEvento', onsubmit: (ev) => {
			ev.preventDefault()
			const f = ev.target.elements, seg = (x) => Math.floor(new Date(x.value).getTime() / 1000), mult = {}
			const parar = (texto, el) => { erro.textContent = texto; el?.focus() }
			for (const c of fatores) {
				const el = f['m:' + c.chave]
				if (!el.value.trim()) continue
				const v = ler('mil', el.value)
				if (!(v > 1000 && v <= c.evento_teto && v % c.passo === 0)) return parar(`${nome(c.chave)}: use mais de 1 e até ${num(c.evento_teto / 1000)}${c.passo > 1 ? `, de ${num(c.passo / 1000)} em ${num(c.passo / 1000)}` : ''}.`, el)
				mult[c.chave] = v
			}
			const marcadas = Object.fromEntries(Object.entries(MARCAS).map(([k, s]) => [k, [...ev.target.querySelectorAll(`input[name="${k}"]:checked`)].map((x) => converte(s, x.value))]))
			if (!Object.keys(mult).length && !marcadas.desafios.length) return parar('Escolha pelo menos um multiplicador.')
			const inicio = seg(f.inicio), fim = seg(f.fim)
			if (!(fim >= inicio + 600 && fim <= inicio + 30 * 86400)) return parar('O evento dura de 10 minutos a 30 dias.', f.fim)
			const chave = novo ? 'ev_' + Date.now() : editando.chave
			if (!novo) tirar()
			doc.push({ tipo: 'evento', chave, alvo: {}, dado: { nome: f.nome.value.trim(), descricao: f.descricao.value.trim(), inicio, fim, ativo: f.ativo.checked, prioridade: Number(f.prioridade.value), combina: f.combina.value, autor: e.autor, ...marcadas, fatores: mult } })
			mudou(); fechar(); recado('Evento nesta tela. Falta guardar no rascunho.')
		} }, h('h2', null, novo ? 'Criar evento' : 'Editar evento'), h('small', null, 'Os jogadores leem o nome e a descrição. Não conte nada da história.'),
		h('div', { class: 'duas' }, campo('Nome', h('input', { name: 'nome', required: true, maxlength: 40, value: e.nome })), campo('Descrição', h('input', { name: 'descricao', required: true, maxlength: 140, value: e.descricao })),
			campo('Começa', h('input', { name: 'inicio', type: 'datetime-local', required: true, value: local(e.inicio) })), campo('Termina', h('input', { name: 'fim', type: 'datetime-local', required: true, value: local(e.fim) })),
			campo('Prioridade (maior vence)', h('input', { name: 'prioridade', type: 'number', min: 0, max: 100, required: true, value: e.prioridade })),
			campo('Com outro evento junto', h('select', { name: 'combina' }, [['sozinho', 'Vale só o de maior prioridade'], ['soma', 'Soma com os que também somam']].map(([v, t]) => h('option', { value: v, selected: v === e.combina }, t))))),
		h('h3', null, 'Multiplicadores (vazio = não mexe)'), h('div', { class: 'duas' }, fatores.map((c) => campo(nome(c.chave), h('input', { name: 'm:' + c.chave, inputmode: 'decimal', autocomplete: 'off', value: e.fatores[c.chave] ? num(e.fatores[c.chave] / 1000) : '' })))),
		Object.entries(MARCAS).map(([k, s]) => seletor(s).length > 0 && h('fieldset', null, h('legend', null, `${k} (nada marcado = ${s === 'desafio' ? 'nenhum' : 'vale em tudo'})`), h('div', null, seletor(s).map((v) => h('label', { class: 'marca' }, h('input', { type: 'checkbox', name: k, value: v, checked: e[k].map(String).includes(v) }), nomeValor(s, v)))))),
		h('label', { class: 'marca' }, h('input', { type: 'checkbox', name: 'ativo', checked: e.ativo }), 'Ligado (acontece sozinho no horário)'), erro,
		h('div', { class: 'fila' }, h('button', { class: 'capsula principal', type: 'submit' }, 'Pôr no rascunho'), botao('Cancelar', fechar), !novo && botao('Tirar evento', () => { tirar(); mudou(); fechar() }, { class: 'capsula fim' })))
	}

	// ---------- guardar, conferir, publicar ----------
	async function salvar() {
		if (ruins.size) throw new Falha('recusa', 'Há um valor que não é número. Conserte antes de guardar.')
		if (eventoMexido()) throw new Falha('recusa', 'Há um evento aberto. Ponha o evento no rascunho ou cancele.')
		const enviado = doc, linha = (i) => ({ chave: i.chave, alvo: i.alvo, ...i.dado }), de = (tipo) => enviado.filter((i) => i.tipo === tipo)
		// shortcut: troca o rascunho inteiro, entao duas abas no mesmo rascunho se sobrescrevem; rever quando houver mais de uma pessoa
		await rpc('salvar', { p_versao: rascunho.id, p_doc: { linhas: de('linha').map(linha), flags: de('flag').map(linha), eventos: de('evento').map((i) => ({ id: i.chave, ...i.dado })) } })
		rascunho.itens = structuredClone(enviado)
		sujo = norma(doc) !== norma(enviado) // mexeu enquanto guardava? continua sem guardar
		rodape()
	}
	function janela(titulo, enviar, texto, ...conteudo) {
		const erro = caixaErro(), ir = h('button', { class: 'capsula principal', type: 'submit' }, texto), j = $('janela'), h2 = h('h2', { id: 'janelaTitulo', tabindex: -1 }, titulo)
		j.replaceChildren(h('form', { onsubmit: (ev) => { ev.preventDefault(); fazer(ir, erro, () => enviar(ev.target.elements, ev.target)) } }, h2, conteudo, erro, h('div', { class: 'fila' }, ir, botao('Cancelar', () => j.close()))))
		j.showModal(); h2.focus()
		return ir
	}
	const campoMotivo = (valor) => campo('Motivo (10 letras ou mais)', h('input', { name: 'motivo', required: true, minlength: 10, maxlength: 1000, value: valor || '' }))
	const lerMotivo = (f) => { const m = f.motivo.value.trim(); if (m.length < 10) { f.motivo.focus(); throw new Falha('recusa', 'Escreva o motivo com 10 letras ou mais.') } return m }
	function novoRascunho(titulo, explica, origem = null, motivo) {
		if (!largar()) return
		janela(titulo, async (f) => {
			const havia = D.rascunhos.map((r) => r.id)
			const r = await mudar('novo_rascunho', { p_ambiente: amb, p_motivo: lerMotivo(f), p_origem: origem, p_tudo: f.tudo?.checked || false }, { duvida: 'Não sei se o rascunho foi criado: a resposta do banco se perdeu.',
				fim: (d) => 'Conferi no banco: o rascunho ' + (d.rascunhos.some((r) => r.criado_por === d.quem && !havia.includes(r.id)) ? 'foi aberto. Nada mudou no jogo.' : 'não foi criado. Pode tentar de novo.') })
			$('janela').close()
			sujo = false
			await abrir(r.versao)
			recado('Rascunho aberto. Nada mudou no jogo.')
		}, 'Criar rascunho', h('p', null, explica), origem > 0 && h('label', { class: 'marca' }, h('input', { type: 'checkbox', name: 'tudo' }), 'Trazer também eventos e liga e desliga. Os daqui serão trocados.'), campoMotivo(motivo))
	}
	async function conferir() {
		if (sujo || digitando()) await salvar()
		const id = rascunho.id, r = await rpc('revisar', { p_versao: id })
		if (sujo || digitando()) throw new Falha('recusa', 'Você mexeu em algo enquanto eu conferia. Aperte Conferir e publicar de novo.')
		const deuCerto = (v) => `Versão ${v} publicada. Falta o jogo aceitar: veja em Servidores daqui a uns 4 minutos.`
		const producao = amb === 'producao', frase = `PUBLICAR producao ${D.ambiente.ultimo + 1}`, por = (n) => r.problemas.filter((p) => p.nivel === n)
		const perigos = [...Map.groupBy(por('perigo'), (p) => p.onde)]
		const parado = !D.ambiente.liberado ? 'Este ambiente ainda não está liberado para publicar.' : !r.em_dia ? 'Outra versão foi publicada depois deste rascunho. Crie um rascunho novo.' : !r.mudancas.length && D.ambiente.ativa ? 'Nada mudou em relação ao que está no ar.' : null
		const lista = producao ? (await celulares()).filter((f) => f.factor_type === 'totp' && f.status === 'verified') : []
		const ir = janela(`Publicar em ${AMBIENTES[amb][0]}`, async (f, form) => {
			const motivo = lerMotivo(f), marcados = [...form.querySelectorAll('[name=perigo]:checked')].map((x) => x.value)
			if (marcados.length < perigos.length) throw new Falha('recusa', 'Marque cada perigo depois de ler.')
			if (producao) {
				if (f.frase.value !== frase) { f.frase.focus(); throw new Falha('recusa', 'Escreva a frase exatamente como pedida.') }
				await conferirCodigo(f.celular ? f.celular.value : lista[0]?.id, f.codigo.value) // o banco exige codigo recente
			}
			const p = await mudar('publicar', { p_versao: id, p_codigo: r.codigo, p_motivo: motivo, p_frase: producao ? frase : null, p_perigos: marcados }, { id, duvida: `Não sei se foi publicado em ${AMBIENTES[amb][0]}: a resposta do banco se perdeu.`,
				fim: (d) => { const v = d.versoes.find((x) => x.id === id); return 'Conferi no banco. ' + (v ? deuCerto(v.numero) : 'Até agora não foi publicado. Pode tentar de novo: o mesmo rascunho não é publicado duas vezes.') } })
			$('janela').close()
			sujo = false
			await abrir()
			recado(deuCerto(p.v))
		}, 'Publicar', parado && caixa('erro', parado), por('erro').map((p) => caixa('erro', `${lugar(p.onde)}: ${p.problema}`)), por('aviso').map((p) => caixa('aviso', `${lugar(p.onde)}: ${p.problema}`)),
		h('div', { class: 'passo' }, h('h3', null, 'O que muda'), tabelaMudancas(r.mudancas)),
		perigos.map(([onde, ps]) => h('label', { class: 'marca aviso perigo' }, h('input', { type: 'checkbox', name: 'perigo', value: onde }), h('span', null, h('b', null, 'Perigo'), `${lugar(onde)}: ${ps.map((p) => p.problema).join('; ')}`))),
		h('p', { class: 'fraco' }, 'Só as próximas partidas mudam. Restaurar depois não desfaz o que as pessoas já ganharam.'),
		campoMotivo(rascunho.motivo), producao && [campo(`Escreva: ${frase}`, h('input', { name: 'frase', autocomplete: 'off', required: true })), lista.length > 1 && campo('Qual celular', escolheCelular(lista)), campo('Código do celular', campoCodigo())])
		ir.disabled = Boolean(parado || r.erros)
	}

	addEventListener('beforeunload', (ev) => { if (pendente()) ev.preventDefault() })
	// o botao que abriu a janela estava travado, e o navegador nao devolve o foco a ele
	$('janela').addEventListener('close', () => { if (document.activeElement === document.body && abriu?.isConnected) abriu.focus() })
	if (!window.CONFIG) return telaEntrada('Não carregou inteiro', h('p', null, 'Faltou um arquivo do painel. Confira a internet e recarregue.'), botao('Recarregar', () => location.reload(), { class: 'capsula principal' }))

	// ---------- tempo parado ----------
	const LIMITE = 15 * 60000
	const avisoParado = h('div', { class: 'aviso', role: 'alert' }, 'Ninguém mexe aqui há 14 minutos. Em 1 minuto o painel sai sozinho.', botao('Continuar aqui', () => { avisoParado.remove(); ($('janela').open ? $('janelaTitulo') : document.querySelector('h1'))?.focus({ preventScroll: true }) }))
	function conferirParado() {
		if (!S) return avisoParado.remove()
		const parado = Date.now() - mexeu
		if (parado >= LIMITE) {
			avisoParado.remove()
			return sair(true, 'O painel saiu sozinho: 15 minutos sem ninguém mexer. Entre de novo.' + perdas())
		}
		const lugar = $('janela').open ? $('janela') : $('recado') // com a janela aberta, o resto da pagina nao recebe clique
		if (parado < LIMITE - 60000) avisoParado.remove()
		else if (avisoParado.parentNode !== lugar) lugar.prepend(avisoParado)
		sessionStorage.setItem(GUARDA, JSON.stringify({ ...S, mexeu }))
	}
	for (const ev of ['pointerdown', 'pointermove', 'keydown', 'wheel', 'click', 'input']) { // leitor de tela e ditado podem mandar so os dois ultimos
		addEventListener(ev, (e) => {
			if (S && Date.now() - mexeu >= LIMITE) { conferirParado(); e.stopPropagation() } // o computador dormiu: o primeiro toque nao revive a sessao nem aciona o botao
			mexeu = Date.now()
		}, { capture: true, passive: true })
	}
	setInterval(conferirParado, 5000)
	document.addEventListener('visibilitychange', conferirParado)
	conferirParado()
	if ($('entrada')) return // saiu agora: a tela de login ja diz por que
	if (!S) return telaLogin()
	telaEntrada('Abrindo', h('p', { role: 'status' }, 'Conferindo a sua sessão.'))
	entrar()
})()
