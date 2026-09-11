# Mesa — identidade visual

## Ideia central

Mesa é um lugar acolhedor onde receitas encontradas, guardadas e compartilhadas se encontram. A identidade combina a familiaridade de uma mesa de cozinha com a organização de um acervo pessoal.

Personalidade: acolhedora, simples, saborosa, organizada e contemporânea.

## Logo

- Símbolo principal: o M integrado a uma mesa.
- Preserve sempre a proporção original; não redesenhe partes isoladamente.
- Área de proteção mínima: a largura de uma das pernas do M em todos os lados.
- Em fundos claros, use a versão laranja. Em fundos laranja ou escuros, use a versão creme.
- O relevo deve continuar sutil: sombra curta e difusa, nunca extrusão pesada.

## Paleta

| Token | Cor | Uso |
| --- | --- | --- |
| `mesaOrange` | `#F7770A` | Cor principal, botões e destaques |
| `mesaOrangeLight` | `#FF8514` | Início de gradientes e estados luminosos |
| `mesaOrangeSoft` | `#FFF0E3` | Fundos selecionados e chips |
| `mesaCream` | `#FFF8EE` | Superfícies quentes e logo invertido |
| `mesaPaper` | `#FFFCF7` | Fundo principal claro |
| `mesaInk` | `#2B211B` | Texto principal |
| `mesaInkMuted` | `#76675E` | Texto secundário |
| `mesaLine` | `#E9DED4` | Divisores e bordas discretas |

O laranja não deve ser usado para textos pequenos sobre fundo creme. Para leitura, prefira `mesaInk`; reserve o laranja para elementos grandes, ícones e ações.

## Tipografia

### Marca e títulos

O nome **mesa** usa um lettering vetorial próprio, desenhado para a marca. As letras são monolineares, arredondadas e possuem pequenas diferenças de ritmo que dão mais personalidade do que uma fonte de sistema.

- Wordmark `mesa`: use somente o lettering vetorial oficial, sempre em minúsculas.
- Título grande: Rounded Bold.
- Título de seção: Rounded Semibold.
- Números de tempo, porções e medidas: Rounded Semibold.

### Textos de interface

Use **SF Pro** padrão para parágrafos, ingredientes e instruções longas. A combinação mantém personalidade nos títulos sem prejudicar a legibilidade das receitas.

SwiftUI:

```swift
Text("mesa")
    .font(.system(size: 44, weight: .bold, design: .rounded))

Text("Minhas receitas")
    .font(.system(.title2, design: .rounded, weight: .semibold))
```

## Formas e profundidade

- Cantos de cards: 20–24 pt.
- Botões: cápsula ou 16–18 pt de raio.
- Chips: cápsula.
- Ícones: traço arredondado, preferencialmente SF Symbols.
- Sombras: baixa opacidade, pouca distância e bastante difusão.
- Evite preto puro; use `mesaInk`.

Sombra-base sugerida: preto ou marrom com 8% de opacidade, `y: 4`, blur visual de aproximadamente 12 pt.

## Fotografia

- Luz natural e quente.
- Enquadramento próximo, com textura real dos alimentos.
- Evite saturação excessiva e cenários muito escuros.
- Cards de receita podem usar gradiente inferior suave para garantir contraste dos textos.

## Splash screen

A splash usa apenas o símbolo e o wordmark, centralizados sobre o gradiente laranja. Não inclua slogan, progresso ou ações. Ela deve aparecer por pouco tempo e continuar visualmente na primeira tela do app.

Arquivo editável: `mesa-splash.svg`.

## Linguagem da interface

- Frases curtas, calorosas e diretas.
- Prefira “Vamos cozinhar?” a mensagens mecânicas.
- Estados vazios devem sugerir uma ação útil.
- Toda mensagem deve existir em português e inglês.
