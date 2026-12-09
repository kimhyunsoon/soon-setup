return {
  {
    'nvim-treesitter/nvim-treesitter',
    branch = 'main',
    lazy = false,
    build = ':TSUpdate',
    config = function()
      local ts = require('nvim-treesitter')

      ts.install({
        'lua',
        'javascript',
        'typescript',
        'tsx',
        'python',
        'html',
        'css',
        'scss',
        'json',
        'vue',
        'svelte',
        'java',
        'go',
        'kotlin',
        'swift',
        'rust',
        'c',
        'cpp',
        'sql',
        'bash',
        'dockerfile',
        'xml',
        'yaml',
        'styled',
        'jsdoc',
        'comment',
        'regex',
        'markdown',
        'markdown_inline',
      })

      local available = nil
      local function is_available(lang)
        available = available or ts.get_available()
        return vim.tbl_contains(available, lang)
      end

      local function attach(buf, lang)
        if not vim.api.nvim_buf_is_valid(buf) then return end
        if not pcall(vim.treesitter.start, buf, lang) then return end
        vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end

      vim.api.nvim_create_autocmd('FileType', {
        group = vim.api.nvim_create_augroup('TreesitterAttach', { clear = true }),
        callback = function(args)
          local buf = args.buf
          -- 일반 markdown 버퍼는 regex 강조를 쓴다. LSP hover 창은 nvim 이 직접 treesitter 를 켠다
          if args.match == 'markdown' then
            vim.treesitter.stop(buf)
            return
          end
          if (vim.b[buf].bigfile_tier or 0) >= 2 then return end
          local lang = vim.treesitter.language.get_lang(args.match)
          if not lang then return end

          if vim.treesitter.language.add(lang) then
            attach(buf, lang)
          elseif is_available(lang) then
            ts.install({ lang }):await(function()
              vim.schedule(function() attach(buf, lang) end)
            end)
          end
        end,
      })
    end,
  }
}
