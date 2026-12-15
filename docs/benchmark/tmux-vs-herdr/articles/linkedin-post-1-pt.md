# Post LinkedIn 1 — tmux vs herdr, a comparação no papel

Mídia: `animation/post1.mp4` (recomendado: o LinkedIn reproduz vídeo em loop no feed) ou `animation/post1.gif`.
Fonte da animação: `animation/post1.html` · para regenerar: `node animation/render.mjs <pasta-de-frames>`.

---

Eu rodo 3 agentes de código em paralelo, cada um no seu git worktree, cada um na sua janela do tmux.

E sempre me faço a mesma pergunta: o que cada um está fazendo agora?

Então comparei o tmux com o herdr, um runtime feito para agentes de código. Por enquanto, só no papel: li código e documentação, ainda não medi nada.

🟢 tmux
+ Está em todo lugar: servidor, CI, container
+ Estável há mais de 15 anos, nenhuma dependência nova
− Não enxerga os agentes: travado, trabalhando ou pronto, tudo aparece como “running”
− Exige muito código de cola: quase 1.000 linhas no meu harness só para descobrir o estado de cada agente

🟣 herdr
+ Sabe o estado de cada agente: working, blocked, idle
+ Feito para automação: CLI em JSON, comandos de espera, notificações
− Projeto jovem: versão 0.x, a API ainda muda
− Mais uma dependência para instalar em cada máquina

O que pesou para mim: com o tmux, um agente parado numa pergunta de permissão continua aparecendo como “running”, e no meu harness ninguém fica sabendo até o timeout de 90 minutos. O herdr marca o mesmo agente como “blocked” e avisa na hora.

Mesmo assim, não vou trocar um pelo outro. O plano é abstrair:
→ uma interface única: iniciar, esperar, ver estado
→ tmux no CI
→ herdr no desenvolvimento local, com uma pessoa olhando

Próximo passo: medir numa execução real. Conto aqui o resultado, inclusive se o papel estiver errado.

Você orquestra agentes em paralelo? Usa o quê?

#AIAgents #ClaudeCode #DeveloperTools #SoftwareEngineering
