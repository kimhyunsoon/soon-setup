local image_extensions = { 'png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp', 'svg', 'ico' }

local function is_image_file(filepath)
  if not filepath then return false end
  local lower_path = filepath:lower()
  for _, ext in ipairs(image_extensions) do
    if lower_path:match('%.' .. ext .. '$') then
      return true
    end
  end
  return false
end

local svg_validation_cache = {}

local function is_valid_svg(filepath)
  if not filepath:lower():match('%.svg$') then return true end
  if svg_validation_cache[filepath] ~= nil then return svg_validation_cache[filepath] end

  local tmpfile = os.tmpname() .. '.png'
  local cmd = string.format(
    'timeout 0.5 magick convert %s -flatten -background none PNG32:%s 2>&1',
    vim.fn.shellescape(filepath), vim.fn.shellescape(tmpfile)
  )
  local result = vim.fn.system(cmd)

  local is_valid = vim.v.shell_error == 0
    and not result:match('[Ee]rror')
    and vim.fn.filereadable(tmpfile) == 1
    and vim.fn.getfsize(tmpfile) > 0

  pcall(os.remove, tmpfile)
  svg_validation_cache[filepath] = is_valid
  return is_valid
end


-- ff 와 fw 는 gitignore 를 따르지 않으므로 빌드 결과물과 캐시는 여기서 직접 뺀다
local excluded_dirs = {
  '.git', 'node_modules', '.pnpm-store', '.yarn', '.cache',
  '.idea', '.vscode',
  'dist', 'build', 'out', '.output',
  '.turbo', '.next', '.nuxt', '.svelte-kit', '.vercel', '.netlify', '.vite', '.wrangler', '.firebase',
  'target',
  '.venv', 'venv', '__pycache__', '.pytest_cache', '.mypy_cache', '.ruff_cache',
  '.gradle',
  'coverage',
}
local excluded_files = {
  'pnpm-lock.yaml', 'package-lock.json', 'yarn.lock', '.DS_Store',
  '*.min.*', '*.pyc', '*.tsbuildinfo',
}

local function exclude_globs()
  local args = {}
  for _, dir in ipairs(excluded_dirs) do
    vim.list_extend(args, { '--glob', '!**/' .. dir .. '/**' })
  end
  for _, file in ipairs(excluded_files) do
    vim.list_extend(args, { '--glob', '!**/' .. file })
  end
  return args
end

-- fzf 정렬기는 공백을 검색어 구분자로 쓴다. 검색어는 ', ' 로만 나누고 그 밖의 공백은 글자로 매칭되도록 이스케이프한다
local function literal_space_sorter(sorter)
  local escape = function(prompt)
    local terms = vim.split(prompt, ', ', { plain = true })
    for i, term in ipairs(terms) do
      terms[i] = (term:gsub('\\? ', '\\ '))
    end
    return table.concat(terms, ' ')
  end
  local scoring = sorter.scoring_function
  local highlighter = sorter.highlighter
  sorter.scoring_function = function(self, prompt, line, ...)
    return scoring(self, escape(prompt), line, ...)
  end
  if highlighter then
    sorter.highlighter = function(self, prompt, display)
      return highlighter(self, escape(prompt), display)
    end
  end
  return sorter
end

-- live_grep 은 기본으로 입력을 글자 그대로 찾고, <C-r> 로 정규식 검색과 오간다
local function live_grep(opts)
  opts = opts or {}
  local regex = opts.regex or false
  require('telescope.builtin').live_grep({
    default_text = opts.default_text,
    prompt_title = regex and '문자열 찾기 (정규식)' or '문자열 찾기',
    additional_args = function()
      local args = { '--hidden', '--no-ignore', '--max-filesize', '1M' }
      if not regex then table.insert(args, '--fixed-strings') end
      return vim.list_extend(args, exclude_globs())
    end,
    attach_mappings = function(_, map)
      local toggle = function(prompt_bufnr)
        local text = require('telescope.actions.state').get_current_line()
        require('telescope.actions').close(prompt_bufnr)
        live_grep({ regex = not regex, default_text = text })
      end
      map('i', '<C-r>', toggle)
      map('n', '<C-r>', toggle)
      return true
    end,
  })
end

-- telescope 검색 결과에서 파일 열기 시 해당 위치로 스크롤
local select_one_or_multi = function(prompt_bufnr)
  local picker = require('telescope.actions.state').get_current_picker(prompt_bufnr)
  local multi = picker:get_multi_selection()
  if not vim.tbl_isempty(multi) then
    require('telescope.actions').close(prompt_bufnr)
    for _, j in pairs(multi) do
      local file_path = j.path or j.filename
      if picker.picker_name == 'git_status' then
        file_path = j.value
      end

      if file_path then
        if j.lnum then
          vim.cmd(string.format('%s +%d %s', 'edit', j.lnum, file_path))
          if j.col then
            local buf = vim.api.nvim_get_current_buf()
            local line_count = vim.api.nvim_buf_line_count(buf)
            if j.lnum <= line_count then
              local line = vim.api.nvim_buf_get_lines(buf, j.lnum - 1, j.lnum, false)[1]
              if line then
                local col = math.min(j.col - 1, #line)
                vim.api.nvim_win_set_cursor(0, {j.lnum, col})
              end
            end
          end
        else
          vim.cmd(string.format('%s %s', 'edit', file_path))
        end
      end
    end
  else
    local selection = require('telescope.actions.state').get_selected_entry()
    require('telescope.actions').close(prompt_bufnr)

    local file_path = selection.path or selection.filename
    if picker.picker_name == 'git_status' then
      file_path = selection.value
    end

    if file_path then
      if selection.lnum then
        vim.cmd(string.format('%s +%d %s', 'edit', selection.lnum, file_path))
        if selection.col then
          vim.schedule(function()
            local buf = vim.api.nvim_get_current_buf()
            local line_count = vim.api.nvim_buf_line_count(buf)
            if selection.lnum <= line_count then
              local line = vim.api.nvim_buf_get_lines(buf, selection.lnum - 1, selection.lnum, false)[1]
              if line then
                local col = math.min(selection.col - 1, #line)
                vim.api.nvim_win_set_cursor(0, {selection.lnum, col})
              end
            end
          end)
        end
      else
        vim.cmd(string.format('%s %s', 'edit', file_path))
      end
    end
  end
end

return {
  'nvim-telescope/telescope.nvim', version = '^0.2.0',
  cmd = 'Telescope',
  keys = {
    -- 탐색
    {
      '<leader>ff',
      '<cmd>Telescope find_files<cr>',
      desc = '[common] 파일 찾기',
    },
    {
      '<leader>fw',
      function() live_grep() end,
      desc = '[common] 문자열 찾기',
    },
    {
       '<leader>fk',
       function()
         -- 모든 플러그인 키매핑이 로드되도록 강제 로드
         local lazy = require('lazy')
         for _, plugin in pairs(lazy.plugins()) do
           if not plugin._.loaded then
             lazy.load({ plugins = { plugin.name } })
           end
         end
         vim.cmd('Telescope keymaps')
       end,
       desc = '[common] 단축키 찾기',
     },
    {
      'gr', function()
      require('telescope.builtin').lsp_references({ include_declaration = false, show_line = false }) end,
      desc = '[lsp] 참조 찾기'
    },
    { 'gd', function() require('telescope.builtin').lsp_definitions() end, desc = '[lsp] 정의로 이동' },
    { 'la', function() vim.lsp.buf.code_action() end, desc = '[lsp] 코드 수정 제안' },
    -- git
    {
      '<leader>gs',
      function()
        require('telescope.builtin').git_status({
          git_command = { 'git', 'status', '--porcelain' },
          entry_maker = function(entry)
            local status = entry:sub(1, 2)
            local file_path = entry:sub(4)

            -- 상태 분류: unstaged/untracked(1), deleted(2), renamed(3), staged(4)
            local order
            local highlight
            if status == '??' then
              -- untracked 파일 (새로 생긴 파일)
              order = 1
              highlight = 'TelescopeResultsGitUntracked'
            elseif status:sub(1, 1) == 'R' then
              -- renamed 파일
              order = 3
              highlight = 'TelescopeResultsGitRenamed'
              -- renamed 파일명 처리: "old -> new" 에서 new만 추출
              local new_path = file_path:match(' %-> (.+)$')
              if new_path then
                file_path = new_path
              end
            elseif status:sub(2, 2) == 'D' then
              -- deleted 파일
              order = 2
              highlight = 'TelescopeResultsGitDeleted'
            elseif status:sub(1, 1) ~= ' ' and status:sub(2, 2) == ' ' then
              -- staged 파일 (unstaged 변경 없음)
              order = 4
              highlight = 'TelescopeResultsGitStaged'
            else
              -- unstaged 파일
              order = 1
              highlight = nil
            end

            return {
              value = file_path,
              display = function(entry)
                local displayer = require('telescope.pickers.entry_display').create({
                  separator = '',
                  items = { { width = vim.fn.strwidth(entry.value) } }
                })
                return displayer({ { entry.value, highlight } })
              end,
              ordinal = string.format('%d_%s', order, file_path),
              path = file_path,
            }
          end,
        })
      end,
      desc = '[git] 변경사항',
    },
    {
    '<leader>gc',
      function()
        require('telescope.builtin').git_commits({
          entry_maker = function(entry)
            local hash = entry:match('^(%w+)')
            local rest = entry:match('^%w+%s*(.+)') or ''
            return {
              display = rest,
              value = hash,
             ordinal = entry,
           }
        end,
      })
      end,
      desc = '[git] 커밋 목록'
    },
    {
      '<leader>gf',
      function()
        require('telescope.builtin').git_bcommits({
          entry_maker = function(entry)
            local hash = entry:match('^(%w+)')
            local rest = entry:match('^%w+%s*(.+)') or ''
            return {
              display = rest,
              value = hash,
              ordinal = entry,
            }
          end,
        })
      end,
      desc = '[git] 현재 파일 커밋 목록'
    },
    {
      '<leader>gb',
      function() require('telescope.builtin').git_branches() end,
      desc = '[git] 브렌치 목록',
    },
    -- 기타..
    {
      '<leader>nh',
      '<cmd>Telescope notify<cr>',
      desc = '[common] 알림 목록',
    },
  },
  dependencies = {
    'nvim-lua/plenary.nvim',
    'nvim-telescope/telescope-ui-select.nvim',
    'tsakirist/telescope-lazy.nvim',
    { 'nvim-telescope/telescope-fzf-native.nvim', build = 'make' },
  },
  config = function()
    local previewers = require('telescope.previewers')

    local IMAGE_PREVIEW_ERROR_MESSAGE = "Image preview is not available"
    local current_image = nil

    -- image.nvim 에러 처리
    local original_notify = vim.notify
    vim.notify = function(msg, level, opts)
      if type(msg) == 'string' and (
         msg:match('magick_cli%.lua')
         or msg:match('negative or zero image size')
         or msg:match('no decode delegate')
         or (msg:match('Error executing callback') and msg:match('image'))
      ) then
        return
      end
      return original_notify(msg, level, opts)
    end

    -- 이미지 클리어 헬퍼 함수
    local function clear_images()
      pcall(function()
        local ok, image = pcall(require, 'image')
        if ok then image.clear() end
      end)
      if current_image then
        pcall(function() current_image:clear() end)
        current_image = nil
      end
    end

    -- SVG를 텍스트로 표시
    local function show_svg_as_text(filepath, bufnr)
      clear_images()

      local file = io.open(filepath, 'r')
      if not file then return false end

      local lines = {}
      for line in file:lines() do
        table.insert(lines, line)
        if #lines > 3000 then break end
      end
      file:close()

      vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
      vim.api.nvim_buf_set_option(bufnr, 'filetype', 'xml')
    end

    -- 이미지 파일 fallback 처리
    local function show_image_fallback(is_svg, filepath, bufnr)
      if is_svg then
        show_svg_as_text(filepath, bufnr)
      else
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { IMAGE_PREVIEW_ERROR_MESSAGE })
      end
    end

    -- Kitty 프로토콜 지원 확인
    local function supports_kitty_protocol()
      local term = os.getenv('TERM') or ''
      return term:match('kitty') or term:match('ghostty') or os.getenv('KITTY_WINDOW_ID') ~= nil
    end

    local buffer_previewer_maker = function(filepath, bufnr, opts)
      opts = opts or {}
      local is_svg = filepath:lower():match('%.svg$')

      if is_image_file(filepath) then
        if is_svg and not is_valid_svg(filepath) then
          show_svg_as_text(filepath, bufnr)
          return
        end

        if not supports_kitty_protocol() then
          show_image_fallback(is_svg, filepath, bufnr)
          return
        end

        local has_image, image = pcall(require, 'image')
        if not has_image then
          show_image_fallback(is_svg, filepath, bufnr)
          return
        end

        vim.schedule(function()
          if not vim.api.nvim_buf_is_valid(bufnr) then return end

          clear_images()

          local winid
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.api.nvim_win_get_buf(win) == bufnr then
              winid = win
              break
            end
          end

          if not winid then
            show_image_fallback(is_svg, filepath, bufnr)
            return
          end

          vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {})
          vim.api.nvim_buf_set_option(bufnr, 'filetype', 'image')

          local success, img = pcall(function()
            return image.from_file(filepath, {
              window = winid,
              buffer = bufnr,
              with_virtual_padding = true,
              inline = true,
              x = 0,
              y = 0,
              width = vim.api.nvim_win_get_width(winid),
              height = vim.api.nvim_win_get_height(winid),
            })
          end)

          if success and img then
            local render_ok = pcall(function()
              current_image = img
              img:render()
            end)

            if not render_ok then
              current_image = nil
              show_image_fallback(is_svg, filepath, bufnr)
            end
          else
            show_image_fallback(is_svg, filepath, bufnr)
          end
        end)
        return
      end

      clear_images()
      previewers.buffer_previewer_maker(filepath, bufnr, opts)
    end

    require('telescope').setup({
      defaults = {
        buffer_previewer_maker = buffer_previewer_maker,
        prompt_prefix = '  ',
        selection_caret = '  ',
        multi_icon = '  ',
        entry_prefix = '   ',
        path_display = { 'truncate' },
        sorting_strategy = 'ascending',
        cache_picker = {
          num_pickers = 10,
        },
        borderchars = {
          prompt = { '─', '│', '─', '│', '┌', '┐', '┘', '└' },
          results = { '─', '│', '─', '│', '┌', '┐', '┘', '└' },
          preview = { '─', '│', '─', '│', '┌', '┐', '┘', '└' },
        },
        layout_config = {
          horizontal = { prompt_position = 'top', preview_width = 0.55 },
          vertical = { mirror = false },
          width = 0.8,
          height = 0.6,
          preview_cutoff = 120,
        },
        preview = {
          filesize_limit = 0.5555,
        },
      },
      pickers = {
        find_files = {
          mappings = {
            i = {
              ['<CR>'] = select_one_or_multi,
            }
          },
          find_command = vim.list_extend(
            { 'rg', '--files', '--hidden', '--no-ignore' },
            exclude_globs()
          ),
        },
        live_grep = {
          mappings = {
            i = {
              ['<CR>'] = select_one_or_multi,
            }
          },
        },
        git_status = {
          mappings = {
            i = {
              ['<CR>'] = select_one_or_multi,
              ['<Tab>'] = function(prompt_bufnr)
                require('telescope.actions').toggle_selection(prompt_bufnr)
                require('telescope.actions').move_selection_next(prompt_bufnr)
              end,
              ['<S-Tab>'] = function(prompt_bufnr)
                require('telescope.actions').toggle_selection(prompt_bufnr)
                require('telescope.actions').move_selection_previous(prompt_bufnr)
              end,
            },
            n = {
              ['<Tab>'] = function(prompt_bufnr)
                require('telescope.actions').toggle_selection(prompt_bufnr)
                require('telescope.actions').move_selection_next(prompt_bufnr)
              end,
              ['<S-Tab>'] = function(prompt_bufnr)
                require('telescope.actions').toggle_selection(prompt_bufnr)
                require('telescope.actions').move_selection_previous(prompt_bufnr)
              end,
            },
          },

        },
        git_commits = {
          mappings = {
            i = {
              ['<CR>'] = function(prompt_bufnr)
                -- 현재 선택된 항목 가져오기
                local selection = require('telescope.actions.state').get_selected_entry()
                -- telescope 창 닫기
                require('telescope.actions').close(prompt_bufnr)
                -- 새 버퍼 생성
                vim.cmd('enew')
                local buf = vim.api.nvim_get_current_buf()
                -- git show 명령어로 커밋 전체 내용 가져오기
                local commit_hash = selection.value
                local result = vim.fn.systemlist('git show --stat --date=format:"%Y-%m-%d %H:%M:%S" --format=fuller ' .. commit_hash)
                -- 커밋 정보를 더 사용자 친화적으로 포맷
                local formatted_result = {}
                for _, line in ipairs(result) do
                  table.insert(formatted_result, line)
                end
                -- 버퍼에 내용 쓰기
                vim.api.nvim_buf_set_lines(buf, 0, -1, false, formatted_result)
                -- 버퍼를 읽기 전용으로 설정
                vim.bo[buf].modifiable = false
                vim.bo[buf].readonly = true
                -- 파일 타입을 git으로 설정 (구문 강조를 위해)
                vim.bo[buf].filetype = 'git'
                -- 버퍼 이름 설정
                vim.api.nvim_buf_set_name(buf, 'Git Commit: ' .. commit_hash:sub(1, 8))
              end,
            },
          },
        },
        git_bcommits = {
          mappings = {
            i = {
              ['<CR>'] = function(prompt_bufnr)
                -- 현재 선택된 항목 가져오기
                local selection = require('telescope.actions.state').get_selected_entry()
                -- telescope 창 닫기
                require('telescope.actions').close(prompt_bufnr)
                -- 커밋 해시에서 해당 파일의 내용 가져오기
                local commit_hash = selection.value
                local result = vim.fn.systemlist('git show ' .. commit_hash .. ':' .. vim.fn.expand('%:.'))
                -- 현재 버퍼의 내용을 덮어쓰기
                vim.api.nvim_buf_set_lines(0, 0, -1, false, result)
                 -- 파일 수정됨 표시
                 vim.bo.modified = true
                 vim.notify('File changed to commit ' .. commit_hash:sub(1, 8), vim.log.levels.INFO)
              end,
            },
          },
        },
        lsp_definitions = {
          mappings = {
            i = {
              ['<CR>'] = select_one_or_multi,
            }
          },
          show_line = false,
        },
        lsp_references = {
          mappings = {
            i = {
              ['<CR>'] = select_one_or_multi,
            }
          },
        },
        lsp_document_symbols = {
          mappings = {
            i = {
              ['<CR>'] = select_one_or_multi,
            }
          },
        },
      },
      extensions = {
        fzf = {
          fuzzy = true,
          override_generic_sorter = true,
          override_file_sorter = true,
          case_mode = 'smart_case',
        },
        ['ui-select'] = {
          require('telescope.themes').get_dropdown {}
        }
      },
    })
    require('telescope').load_extension('ui-select')
    require('telescope').load_extension('fzf')
    local config = require('telescope.config').values
    local file_sorter, generic_sorter = config.file_sorter, config.generic_sorter
    config.file_sorter = function(...) return literal_space_sorter(file_sorter(...)) end
    config.generic_sorter = function(...) return literal_space_sorter(generic_sorter(...)) end
    vim.cmd([[
      highlight! link TelescopeSelection TabLine
      highlight! link TelescopeResultsGitDeleted GitSignsDelete
      highlight! link TelescopeResultsGitRenamed GitSignsChange
      highlight! link TelescopeResultsGitUntracked Comment
      highlight! link TelescopeResultsGitStaged GitSignsAdd
    ]])

    -- Telescope 종료 시 이미지 클리어
    vim.api.nvim_create_autocmd('FileType', {
      pattern = 'TelescopePrompt',
      callback = function(args)
        vim.api.nvim_create_autocmd('BufLeave', {
          buffer = args.buf,
          once = true,
          callback = function()
            vim.schedule(clear_images)
          end,
        })
      end,
    })
  end
}
