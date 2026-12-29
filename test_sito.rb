#!/usr/bin/env ruby
# frozen_string_literal: true

# Test suite for sito. Run with: ruby test_sito.rb

require 'fileutils'
require 'English'
require 'rbconfig'
require 'tmpdir'
require_relative 'sito'

$passed = 0
$failed = 0

def check(name)
  yield
  $passed += 1
  puts "ok #{$passed + $failed} - #{name}"
rescue StandardError => error
  $failed += 1
  puts "not ok #{$passed + $failed} - #{name}: #{error.message}"
end

def assert(condition, message = 'assertion failed')
  raise message unless condition
end

def assert_includes(haystack, needle, message = nil)
  raise(message || "expected to find #{needle.inspect}") unless haystack.include?(needle)
end

def assert_excludes(haystack, needle, message = nil)
  raise(message || "did not expect to find #{needle.inspect}") if haystack.include?(needle)
end

def assert_equal(expected, actual, message = nil)
  raise(message || "expected #{expected.inspect}, got #{actual.inspect}") unless expected == actual
end

def build_site(files, opts = {})
  title = opts.fetch(:title, 'Test Site')
  template = opts[:template]
  Dir.mktmpdir('sito-test') do |dir|
    src = File.join(dir, 'src')
    out = File.join(dir, 'out')
    files.each do |name, content|
      path = File.join(src, name)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, content)
    end
    site = Sito::Site.new(source: src, destination: out, title: title, template: template, quiet: true)
    site.build
    yield out, site
  end
end

def read(path)
  File.read(path)
end

check 'renders headings and paragraphs' do
  build_site('a.md' => "# Title\n\nA paragraph.\n") do |out|
    html = read(File.join(out, 'a.html'))
    assert_includes html, '<h1>Title</h1>'
    assert_includes html, '<p>A paragraph.</p>'
  end
end

check 'renders inline bold, italic, code and links' do
  build_site('a.md' => "**bold** and *italic* and `code` and [a link](https://example.com)\n") do |out|
    html = read(File.join(out, 'a.html'))
    assert_includes html, '<strong>bold</strong>'
    assert_includes html, '<em>italic</em>'
    assert_includes html, '<code>code</code>'
    assert_includes html, '<a href="https://example.com">a link</a>'
  end
end

check 'escapes raw HTML in the source' do
  build_site('a.md' => "Hello <script>alert('x')</script> and <b>bold</b>\n") do |out|
    html = read(File.join(out, 'a.html'))
    assert_excludes html, '<script>'
    assert_includes html, '&lt;script&gt;'
    assert_excludes html, '<b>bold</b>'
  end
end

check 'renders fenced code with a language class' do
  build_site('a.md' => "```ruby\nputs \"<hi>\"\n```\n") do |out|
    html = read(File.join(out, 'a.html'))
    assert_includes html, '<pre><code class="language-ruby">'
    assert_includes html, 'puts &quot;&lt;hi&gt;&quot;'
  end
end

check 'renders unordered and ordered lists' do
  build_site('a.md' => "- one\n- two\n\n1. first\n2. second\n") do |out|
    html = read(File.join(out, 'a.html'))
    assert_includes html, "<ul>\n<li>one</li>"
    assert_includes html, "<ol>\n<li>first</li>"
  end
end

check 'renders blockquotes' do
  build_site('a.md' => "> quoted words\n") do |out|
    html = read(File.join(out, 'a.html'))
    assert_includes html, '<blockquote>'
    assert_includes html, '<p>quoted words</p>'
  end
end

check 'renders horizontal rules' do
  build_site('a.md' => "above\n\n---\n\nbelow\n") do |out|
    html = read(File.join(out, 'a.html'))
    assert_includes html, '<hr>'
  end
end

check 'uses the front matter title and date' do
  build_site('a.md' => "---\ntitle: Custom title\ndate: 2026-03-04\n---\n\nBody text.\n") do |out|
    html = read(File.join(out, 'a.html'))
    assert_includes html, '<title>Custom title'
    assert_includes read(File.join(out, 'index.html')), 'March 4, 2026'
  end
end

check 'falls back to the first heading for the title' do
  build_site('a.md' => "# From the heading\n\nBody.\n") do |out|
    assert_includes read(File.join(out, 'index.html')), 'From the heading'
  end
end

check 'falls back to the file name for the title' do
  build_site('my_great-post.md' => "Just a paragraph.\n") do |out|
    assert_includes read(File.join(out, 'index.html')), 'My Great Post'
  end
end

check 'skips drafts' do
  build_site('a.md' => "# Live\n", 'b.md' => "---\ntitle: Hidden\ndraft: true\n---\n\nsecret\n") do |out, site|
    assert !File.exist?(File.join(out, 'b.html')), 'draft page was written'
    assert_equal 1, site.stats[:skipped]
    assert_excludes read(File.join(out, 'index.html')), 'Hidden'
  end
end

check 'nested pages keep their directory structure' do
  build_site('posts/2026/hello.md' => "# Nested\n") do |out|
    assert File.file?(File.join(out, 'posts/2026/hello.html')), 'nested page missing'
  end
end

check 'index lists pages newest first' do
  build_site(
    'old.md' => "---\ntitle: Old\ndate: 2025-01-01\n---\n\nOld body.\n",
    'new.md' => "---\ntitle: New\ndate: 2026-06-01\n---\n\nNew body.\n",
    'undated.md' => "---\ntitle: Undated\n---\n\nNo date.\n"
  ) do |out|
    index = read(File.join(out, 'index.html'))
    assert index.index('New') < index.index('Old'), 'index is not newest first'
    assert index.index('Old') < index.index('Undated'), 'undated page should sort last'
  end
end

check 'index links to every generated page' do
  build_site('a.md' => "# A\n", 'posts/b.md' => "# B\n") do |out|
    index = read(File.join(out, 'index.html'))
    assert_includes index, 'href="a.html"'
    assert_includes index, 'href="posts/b.html"'
  end
end

check 'index shows an excerpt' do
  build_site('a.md' => "# A\n\nThis is the opening paragraph with **markup** in it.\n") do |out|
    index = read(File.join(out, 'index.html'))
    assert_includes index, 'This is the opening paragraph with markup in it.'
  end
end

check 'subdirectory pages link back to the index' do
  build_site('posts/deep/b.md' => "# B\n") do |out|
    html = read(File.join(out, 'posts/deep/b.html'))
    assert_includes html, 'href="../../index.html"'
  end
end

check 'a custom template receives the placeholders' do
  Dir.mktmpdir('sito-template') do |dir|
    template = File.join(dir, 'layout.html')
    File.write(template, "<html><head><title>{{title}}</title></head><body>{{nav}}<main>{{content}}</main><p>{{generator}}</p></body></html>")
    build_site({ 'a.md' => "# Custom\n\nBody.\n" }, template: template) do |out|
      html = read(File.join(out, 'a.html'))
      assert_includes html, '<main><h1>Custom</h1>'
      assert_includes html, '<p>sito 1.0.0</p>'
      assert_excludes html, '{{content}}'
    end
  end
end

check 'an index.md becomes the home page' do
  build_site('index.md' => "# Welcome home\n\nHello.\n", 'a.md' => "# A\n") do |out|
    home = read(File.join(out, 'index.html'))
    assert_includes home, 'Welcome home'
    assert_includes home, '<div class="listing">'
    assert_includes home, 'href="a.html"'
    assert_excludes home, '<h1>Test Site</h1>'
  end
end

check 'javascript URLs are neutralized' do
  build_site('a.md' => "[click me](javascript:alert(1))\n") do |out|
    html = read(File.join(out, 'a.html'))
    assert_excludes html, 'javascript:'
    assert_includes html, '<a href="#">click me</a>'
  end
end

check 'renders images' do
  build_site('a.md' => "![a cat](cat.png)\n") do |out|
    html = read(File.join(out, 'a.html'))
    assert_includes html, '<img src="cat.png" alt="a cat">'
  end
end

check 'a missing source directory raises an error' do
  Dir.mktmpdir('sito-missing') do |dir|
    site = Sito::Site.new(source: File.join(dir, 'nope'), destination: File.join(dir, 'out'), quiet: true)
    raised = begin
      site.build
      false
    rescue Sito::Error => error
      error.message.include?('source directory not found')
    end
    assert raised, 'no Sito::Error was raised'
  end
end

check 'the CLI builds a site and exits 0' do
  Dir.mktmpdir('sito-cli') do |dir|
    src = File.join(dir, 'src')
    out = File.join(dir, 'out')
    FileUtils.mkdir_p(src)
    File.write(File.join(src, 'a.md'), "# CLI page\n")
    ok = system(RbConfig.ruby, File.join(__dir__, 'sito.rb'), 'build', src, out, '--title', 'CLI Site',
                out: File::NULL, err: File::NULL)
    assert ok, 'the CLI exited non-zero'
    assert File.file?(File.join(out, 'index.html')), 'no index was written'
    assert_includes read(File.join(out, 'index.html')), 'CLI Site'
  end
end

check 'the CLI exits 2 with no arguments' do
  Dir.mktmpdir('sito-cli') do |dir|
    ok = system(RbConfig.ruby, File.join(__dir__, 'sito.rb'), out: File::NULL, err: File::NULL)
    assert_equal false, ok
    assert_equal 2, $CHILD_STATUS.exitstatus
  end
end

check 'the CLI exits 1 when the template is missing' do
  Dir.mktmpdir('sito-cli') do |dir|
    src = File.join(dir, 'src')
    FileUtils.mkdir_p(src)
    File.write(File.join(src, 'a.md'), "# A\n")
    ok = system(RbConfig.ruby, File.join(__dir__, 'sito.rb'), src, File.join(dir, 'out'),
                '--template', File.join(dir, 'missing.html'), out: File::NULL, err: File::NULL)
    assert_equal false, ok
  end
end

puts
puts "#{$passed} passed, #{$failed} failed"
exit($failed.zero? ? 0 : 1)
