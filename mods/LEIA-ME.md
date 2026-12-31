# Como criar um mod

Cada arquivo `.mod` desta pasta vira parte do patch. Exemplo pequeno: `retry.mod`.

    @toggle id | Nome no launcher | Descrição | Nome em inglês | Descrição em inglês
    @var NOME              uma palavra de memória, começa em zero
    @code NOME             uma rotina nova; o endereço é escolhido sozinho
        ifoff t7, id, fim  pula para "fim" se o mod estiver desligado (usa t7)
        lwv  t0, NOME      lê a variável
        swv  t0, NOME, t7  grava a variável (usa t7)
        lwcv f0, NOME, t7  o mesmo para números com vírgula (swcv grava)
    fim:
        jr   ra
        nop
    @at 0x123456           instruções gravadas por cima das do jogo
        jal  NOME
        word NOME          grava o endereço de uma rotina (ou um número) numa tabela do jogo

- Desligado, o mod deve refazer o que o jogo fazia naquele ponto.
- `#` começa um comentário. As instruções aceitas estão em `launcher/modkit.py`.
- Depois de editar: **Recarregar**, **Instalar mods** e reiniciar o jogo.
- Dois mods não podem mudar o mesmo endereço; o launcher avisa.
- Endereços já conhecidos do jogo: `NOTES.md`.
