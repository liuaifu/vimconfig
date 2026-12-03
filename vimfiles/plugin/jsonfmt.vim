" ============================================================================
" jsonfmt.vim - 一键格式化 JSON（GVim/Vim）
" 作者：土星
" ----------------------------------------------------------------------------
" 用法：
"   :JsonFormat            格式化整个缓冲区
"   :'<,'>JsonFormat       格式化选中的行（可视模式下输入 : 后会自动补范围）
"   工具栏按钮             “Format JSON”（图标：花括号 + 文本行）
"
" 配置（写在 vimrc 中）：
"   let g:jsonfmt_indent    = 2    " 缩进空格数，默认 2
"   let g:jsonfmt_no_toolbar = 1   " 设为 1 则不添加工具栏按钮
" ============================================================================

if exists('g:loaded_jsonfmt')
  finish
endif
let g:loaded_jsonfmt = 1

let s:cpo_save = &cpo
set cpo&vim

" 插件根目录（.../vimfiles）
let s:root = expand('<sfile>:p:h:h')

" ---------------------------------------------------------------------------
" 命令
" ---------------------------------------------------------------------------
command! -range=% -bar JsonFormat call jsonfmt#format(<line1>, <line2>)

" ---------------------------------------------------------------------------
" <Plug> 映射，供用户自行绑定（插件默认不占用按键）
" ---------------------------------------------------------------------------
nnoremap <silent> <Plug>(jsonfmt) :<C-U>JsonFormat<CR>
xnoremap <silent> <Plug>(jsonfmt) :<C-U>JsonFormat<CR>

" ---------------------------------------------------------------------------
" 工具栏按钮
" ---------------------------------------------------------------------------
function! s:install_toolbar() abort
  if !has('gui_running') || !has('menu')
    return
  endif
  if get(g:, 'jsonfmt_no_toolbar', 0)
    return
  endif

  let l:icon = substitute(s:root . '/bitmaps/jsonfmt.bmp', '\\', '/', 'g')
  if !filereadable(l:icon)
    return
  endif
  let l:icon = escape(l:icon, ' |')

  " 先移除旧项，避免重复加载插件时出现两个按钮
  silent! execute 'aunmenu ToolBar.Format\ JSON'
  silent! execute 'amenu <silent> icon=' . l:icon
        \ . ' 1.999 ToolBar.Format\ JSON :JsonFormat<CR>'
  " 悬停提示（与其它工具栏按钮一样的效果）
  silent! execute 'tmenu ToolBar.Format\ JSON 格式化 JSON'
endfunction

" menu.vim 可能在插件之后才加载（默认启动顺序），所以等到 VimEnter 再装按钮；
" 如果是运行中手动 :source 本文件，则立即安装。
if exists('v:vim_did_enter') && v:vim_did_enter
  call s:install_toolbar()
else
  augroup jsonfmt_toolbar
    autocmd!
    autocmd VimEnter * call s:install_toolbar()
  augroup END
endif

let &cpo = s:cpo_save
unlet s:cpo_save
