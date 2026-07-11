# `file-clip.nvim` Spec

## Goal

Criar um plugin para Neovim análogo ao `img-clip.nvim`, mas voltado para arquivos arbitrários, não apenas imagens do clipboard.

O plugin deve permitir:

1. pegar um arquivo de origem
2. copiar esse arquivo para uma pasta de assets do projeto
3. criar diretórios automaticamente
4. inserir no buffer o link correto em Markdown/HTML/etc.
5. suportar configuração global e configuração local por projeto

## Main use case

Projeto Astro com conteúdo em:

```text
src/content/sinapses/<slug>.md
```

e assets públicos em:

```text
public/sinapses/<slug>/
```

Exemplo:

Arquivo atual:

```text
src/content/sinapses/primeiro-escrever-depois-descobrir.md
```

Usuário roda:

```vim
:PasteFile
```

ou:

```vim
:AttachFile /tmp/diagram.pdf
```

O plugin deve:

1. detectar o contexto do arquivo atual
2. copiar o arquivo para:

```text
public/sinapses/primeiro-escrever-depois-descobrir/diagram.pdf
```

3. inserir:

```md
[diagram.pdf](/sinapses/primeiro-escrever-depois-descobrir/diagram.pdf)
```

Ou, se for um arquivo renderizável como imagem:

```md
![caption](/sinapses/primeiro-escrever-depois-descobrir/animacao.gif)
```

## Non-goals

- Não depender de Obsidian, Telekasten ou outro sistema de notas.
- Não assumir que tudo é imagem.
- Não depender de clipboard binário de imagem.
- Não exigir file manager externo.

## Commands

### `:PasteFile`

Usa um caminho de arquivo ou URI vindo do clipboard do sistema.

Deve suportar ao menos:

- caminho absoluto
- `file://...`

Opcional no futuro:

- URLs remotas

### `:AttachFile [path]`

Aceita caminho explícito opcional.

Se omitido, deve pedir o caminho ao usuário.

### Lua API

```lua
require("file-clip").attach_file(opts, source)
```

## Default behavior

- copiar arquivo por padrão
- preservar extensão
- preservar o nome original do arquivo por padrão
- não pedir um novo nome por padrão
- criar diretórios automaticamente
- inserir link Markdown em buffers Markdown
- salvar em `assets`, usando caminho relativo ao diretório de trabalho
- não mover nem apagar o arquivo de origem

## Config shape

Idealmente, a API deve espelhar `img-clip.nvim` o máximo possível:

```lua
require("file-clip").setup({
  default = {
    dir_path = "assets",
    url_path = nil,
    use_absolute_path = false,
    relative_to_current_file = false,
    relative_template_path = true,
    prompt_for_file_name = false,
    show_dir_path_in_prompt = false,
    overwrite = false,
    confirm_on_overwrite = true,
    normalize_spaces = false,
    template = "$FILE_PATH",
    insert_mode_after_paste = true,
    insert_template_after_cursor = true,
  },
  filetypes = {
    markdown = {
      template = "[$CURSOR]($FILE_PATH)",
    },
  },
  files = {},
  dirs = {},
  custom = {},
})
```

## Important options

- `dir_path: string | fun(): string`
- `url_path: nil | string | fun(): string`
- `use_absolute_path: boolean | fun(): boolean`
- `relative_to_current_file: boolean | fun(): boolean`
- `relative_template_path: boolean | fun(): boolean`
- `prompt_for_file_name: boolean | fun(): boolean`
- `show_dir_path_in_prompt: boolean | fun(): boolean`
- `overwrite: boolean | fun(): boolean`
- `confirm_on_overwrite: boolean | fun(): boolean`
- `template: string | fun(context): string`
- `templates_by_extension: table`

### Destination path and link path

`dir_path` sempre representa o diretório real no filesystem para onde o arquivo
será copiado.

Por padrão, `url_path = nil`. Nesse caso, `$FILE_PATH` é calculado a partir do
destino real, respeitando `use_absolute_path`, `relative_to_current_file` e
`relative_template_path`, como no `img-clip.nvim`.

Quando `url_path` for definido, ele representa apenas o diretório exposto no
link inserido. O nome final do arquivo é acrescentado automaticamente. Essa
opção permite, por exemplo, copiar para `public/sinapses/<slug>/` e inserir um
link para `/sinapses/<slug>/`.

`url_path` não altera o local de cópia e, quando definido, não é modificado
pelas opções de relatividade do filesystem.

### File name

O nome original do arquivo, incluindo sua extensão, é usado por padrão. Se
`prompt_for_file_name = true`, o plugin pede apenas um novo nome-base e mantém
a extensão original. A extensão não é configurável e não há conversão de
formato.

## Template placeholders

Obrigatórios:

- `$FILE_NAME`
- `$FILE_NAME_NO_EXT`
- `$FILE_PATH`
- `$LABEL`
- `$CURSOR`
- `$EXTENSION`

### Template context

```lua
{
  file_path = "...",
  file_name = "diagram.pdf",
  file_name_no_ext = "diagram",
  extension = "pdf",
  label = "diagram",
  cursor = "$CURSOR",
  source_path = "/tmp/diagram.pdf",
}
```

## Filetype behavior

### Markdown

Arquivo genérico:

```md
[$CURSOR]($FILE_PATH)
```

Arquivo visual por extensão:

```md
![$CURSOR]($FILE_PATH)
```

### HTML

Imagem:

```html
<img src="$FILE_PATH" alt="$CURSOR">
```

Arquivo genérico:

```html
<a href="$FILE_PATH">$CURSOR</a>
```

## Extension-aware behavior

Tratar como imagem embutível por padrão:

- `png`
- `jpg`
- `jpeg`
- `gif`
- `webp`
- `svg`
- `avif`

Tratar os demais como arquivos genéricos, salvo override.

## Project-local config

Suportar um arquivo local por projeto, análogo ao `.img-clip.lua`.

Nome recomendado:

```text
.file-clip.lua
```

O plugin deve procurar `.file-clip.lua` no diretório do arquivo atual e subir
pelos diretórios ancestrais. Se encontrar mais de um, deve usar o mais próximo
do arquivo atual.

O arquivo deve retornar uma tabela de opções com o mesmo formato aceito por
`setup()`. Essa tabela sobrescreve a configuração global, seguindo o
comportamento do `.img-clip.lua` no `img-clip.nvim`.

Isso é importante porque o layout de assets muda por projeto.

Exemplo de caso real:

- conteúdo em `src/content/sinapses/*.md`
- assets em `public/sinapses/<slug>/`

```lua
local slug = vim.fn.expand("%:t:r")

return {
  default = {
    dir_path = "public/sinapses/" .. slug,
    url_path = "/sinapses/" .. slug,
  },
}
```

## Clipboard behavior

Em Wayland, o clipboard pode conter:

- caminho de arquivo em texto puro
- `file://...`

O plugin deve normalizar ambos.

É aceitável se a v1 suportar apenas clipboard textual contendo caminhos de arquivo.

## Path handling requirements

- normalizar caminhos com segurança
- suportar espaços no nome do arquivo
- preservar extensão por padrão
- calcular caminho relativo corretamente quando configurado
- fazer URL encode do path quando necessário

## Overwrite behavior

- se o destino existir e `overwrite = false`, abortar com mensagem clara
- se `overwrite = true` e `confirm_on_overwrite = true`, pedir confirmação antes de sobrescrever

## Error handling

Mensagens claras para:

- arquivo de origem inexistente
- caminho sem permissão de leitura
- falha ao criar diretório
- clipboard inválido
- configuração inválida

## Logging

- usar `vim.notify`
- modo verboso opcional

## Suggested internal modules

- `init.lua`
- `config.lua`
- `fs.lua`
- `clipboard.lua`
- `markup.lua`
- `commands.lua`

## Implementation guidance

- preferir Lua puro com `vim.uv` ou `vim.loop` para filesystem
- shell out só quando realmente necessário
- manter arquitetura parecida com `img-clip.nvim`
- evitar dependências pesadas

## Tests

Adicionar testes para:

1. copiar arquivo para diretório configurado
2. criar diretório aninhado automaticamente
3. renderizar path relativo corretamente
4. escolher template de imagem para `gif/png`
5. escolher template genérico para `pdf`
6. respeitar `.file-clip.lua`
7. normalizar `file://...`
8. recusar overwrite quando configurado
9. preservar nome e extensão do arquivo de origem
10. usar `url_path` no link sem alterar o destino em `dir_path`

## Minimal acceptance criteria for v1

1. `:AttachFile` aceita caminho explícito
2. copia arquivo para o diretório destino
3. cria diretórios automaticamente
4. insere link Markdown correto
5. suporta `.file-clip.lua`
6. distingue imagem vs. arquivo genérico por extensão
7. preserva o nome e a extensão do arquivo de origem
8. suporta `url_path` separado de `dir_path`

## Nice-to-have after v1

- drag and drop
- download de URL remota
- integração com picker
- múltiplos arquivos por operação
- helpers específicos para slugs/posts
