# sito

A small static site generator in Ruby. Point it at a folder of Markdown files and
it writes an HTML site with a home page that lists every page, newest first.

Standard library only: no gems, no build step, one file.

## Requirements

Ruby 2.7 or newer. Developed and tested on Ruby 3.0.2.

## Usage

```sh
ruby sito.rb build <source-dir> <output-dir> [options]
```

`build` is optional, so `ruby sito.rb notes/ site/` works too.

| Option | Meaning |
| --- | --- |
| `--title TITLE` | site title used in the pages and the home page (default `sito`) |
| `--template FILE` | layout file with `{{...}}` placeholders instead of the built-in one |
| `--clean` | delete the output directory before writing |
| `--quiet` | do not list every written file |
| `-v`, `--version` | version |
| `-h`, `--help` | usage |

Exit status: `0` success, `1` a build error (missing source directory, missing
template, unreadable file), `2` a usage error.

## Example

```sh
mkdir -p notes/posts
cat > notes/posts/hello.md <<'MD'
---
title: Hello, world
date: 2026-12-20
---

# Hello, world

A first post with **bold**, *italic*, `code` and a [link](https://example.com).

```ruby
puts "hi"
```
MD

ruby sito.rb notes site --title "My notes"
```

```
  wrote posts/hello.html
  wrote index.html
Built 1 page(s) into /home/you/site
```

`site/index.html` lists the post with its date and opening paragraph;
`site/posts/hello.html` holds the rendered page with a link back to the home page.

## Writing pages

Each `.md`, `.markdown` or `.mkd` file under the source directory becomes one
page, keeping its subdirectories (`posts/hello.md` → `posts/hello.html`).
A file named `index.md` at the top level becomes the home page, and the page
listing is appended below its content.

Front matter at the top of a file is optional:

```markdown
---
title: Custom title
date: 2026-03-04
draft: true
---
```

- `title` — defaults to the first heading in the file, then to a humanized file name.
- `date` — used for sorting the home page and shown under each entry.
- `draft: true` — the page is skipped and not written.

### Markdown supported

Headings (`#` to `######`), paragraphs, `**bold**`, `*italic*`, `~~strikethrough~~`,
`` `inline code` ``, fenced code blocks with an optional language, links, images,
unordered and ordered lists, blockquotes, horizontal rules, and hard line breaks
(two trailing spaces).

Not supported on purpose: raw HTML passthrough (it is escaped), tables, nested
lists and footnotes. The generator escapes everything it does not understand, so
a stray `<script>` in a post is shown as text instead of running.

### Custom layout

Pass `--template layout.html` with a file containing any of these placeholders:

| Placeholder | Value |
| --- | --- |
| `{{title}}` | page title, with the site title appended |
| `{{page_title}}` | page title alone |
| `{{site_title}}` | site title |
| `{{content}}` | rendered page body |
| `{{nav}}` | site title on the home page, a back link elsewhere |
| `{{date}}` | page date as `YYYY-MM-DD`, empty when there is none |
| `{{generator}}` | `sito 1.0.0` |

## How it works

1. Read every Markdown file under the source directory, parse optional front matter.
2. Skip drafts.
3. Render each file with a small line-based Markdown renderer: blocks first,
   then inline markup, with HTML escaping on the way in and safe URL schemes
   (`http`, `https`, `mailto`, `ftp`, relative) on the way out.
4. Write each page to the output directory, creating subdirectories as needed.
5. Write `index.html`: the home page content if there is one, then a listing of
   every other page sorted by date, newest first, undated pages last.

## Tests

```sh
ruby test_sito.rb
```

24 checks covering headings and paragraphs, inline markup, HTML escaping, fenced
code, lists, blockquotes, horizontal rules, front matter, title fallbacks,
drafts, nested directories, index ordering, index links, excerpts, back links,
custom templates, `index.md` as the home page, URL sanitizing, images, a missing
source directory, and the CLI exit codes.

## License

MIT. See [LICENSE](LICENSE).
