-- Merges origin's default branch into the current one, then pushes.
-- With open_mr, the push also asks GitLab to open a merge request.
local function sync(open_mr)
  local cwd = vim.fs.root(0, '.git') or vim.fn.getcwd()

  local function git(args, on_done)
    vim.system(
      vim.list_extend({ 'git' }, args),
      { cwd = cwd, text = true, env = { GIT_TERMINAL_PROMPT = '0' } },
      vim.schedule_wrap(function(res)
        on_done(res.code == 0, vim.trim(res.stdout .. res.stderr))
      end)
    )
  end

  local function fail(msg)
    vim.notify(msg, vim.log.levels.ERROR)
  end

  git({ 'symbolic-ref', '--short', 'refs/remotes/origin/HEAD' }, function(found, out)
    local base = found and out or 'origin/main'
    local target = base:gsub('^origin/', '')

    git({ 'branch', '--show-current' }, function(_, branch)
      if branch == '' or branch == target then
        return fail('Sync: switch to a feature branch first')
      end

      git({ 'fetch', 'origin' }, function(fetched, fetch_out)
        if not fetched then
          return fail(fetch_out)
        end

        git({ 'merge', '--no-edit', base }, function(merged, merge_out)
          vim.cmd.checktime()
          if not merged then
            fail(merge_out)
            if merge_out:find('CONFLICT', 1, true) then
              vim.cmd('DiffviewOpen -C' .. vim.fn.fnameescape(cwd))
            end
            return
          end

          local push = { 'push', '-u' }
          if open_mr then
            vim.list_extend(push, { '-o', 'merge_request.create', '-o', 'merge_request.target=' .. target })
          end
          vim.list_extend(push, { 'origin', 'HEAD' })
          git(push, function(pushed, push_out)
            if not pushed then
              return fail(push_out)
            end
            vim.notify(merge_out .. '\n' .. push_out)
          end)
        end)
      end)
    end)
  end)
end

return {
  'tpope/vim-fugitive',
  config = function()
    vim.keymap.set('n', '<leader>gs', vim.cmd.Git, { desc = 'Status' })
    vim.keymap.set('n', '<leader>gp', function()
      vim.cmd.Git 'pull'
    end, { desc = 'Pull' })

    vim.api.nvim_create_user_command('GitSync', function(cmd)
      sync(cmd.bang)
    end, { bang = true, desc = 'Merge the default branch and push (! opens an MR)' })
    vim.keymap.set('n', '<leader>gm', '<cmd>GitSync<cr>', { desc = 'Merge main and push' })

    -- vim.keymap.set('n', '<leader>gp', function()
    --   vim.cmd.Git 'pull'
    -- end, { desc = '[G]it [P]ull' })
  end,
}
