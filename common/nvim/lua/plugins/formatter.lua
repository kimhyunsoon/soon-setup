return {
  'mhartington/formatter.nvim',
  event = { 'BufWritePost' },
  config = function()
    require('formatter').setup({
      logging = false,
      filetype = {
        -- Prettier를 사용할 파일 타입들
        javascript = { require('formatter.defaults.prettier') },
        typescript = { require('formatter.defaults.prettier') },
        javascriptreact = { require('formatter.defaults.prettier') },
        typescriptreact = { require('formatter.defaults.prettier') },
        vue = { require('formatter.defaults.prettier') },
        css = { require('formatter.defaults.prettier') },
        scss = { require('formatter.defaults.prettier') },
        html = { require('formatter.defaults.prettier') },
        json = { require('formatter.defaults.prettier') },
        jsonc = { require('formatter.defaults.prettier') },
        yaml = { require('formatter.defaults.prettier') },
        mjs = { require('formatter.defaults.prettier') },
        markdown = { require('formatter.defaults.prettier') },

        xml = {
          function()
            return {
              exe = 'xmllint',
              args = { '--format', '-' },
              stdin = true,
            }
          end,
        },

        -- rustfmt 는 stdin 입력 시 Cargo.toml 의 edition 을 읽지 않으므로 직접 넘긴다
        rust = {
          function()
            local edition = '2021'
            local cargo = vim.fs.find('Cargo.toml', {
              upward = true,
              path = vim.fs.dirname(vim.api.nvim_buf_get_name(0)),
            })[1]
            if cargo then
              for line in io.lines(cargo) do
                local found = line:match('^%s*edition%s*=%s*"(%d+)"')
                if found then
                  edition = found
                  break
                end
              end
            end
            return {
              exe = 'rustfmt',
              args = { '--edition', edition, '--emit=stdout' },
              stdin = true,
            }
          end,
        },

        lua = {
          require('formatter.filetypes.lua').stylua,
        },

        ['*'] = {
          require('formatter.filetypes.any').indent,
          require('formatter.filetypes.any').trim_whitespace,
        },
      },
    })

    -- 저장 시 자동으로 포매팅을 실행하는 Autocmd 설정
    vim.api.nvim_create_autocmd('BufWritePost', {
      group = vim.api.nvim_create_augroup('FormatOnSave', { clear = true }),
      pattern = '*',
      callback = function()
        -- :ws로 저장한 경우 포매팅 건너뛰기
        if vim.g.format_disable_once then
          vim.g.format_disable_once = false
          return
        end
        vim.cmd('FormatWrite')
      end,
    })
  end,
}
