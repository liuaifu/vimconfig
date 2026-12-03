" ============================================================================
" jsonfmt.vim - JSON 格式化核心实现（纯 Vimscript，无外部依赖）
" ============================================================================

let s:save_cpo = &cpo
set cpo&vim

" 格式化 [line1, line2] 范围内的 JSON 文本
function! jsonfmt#format(line1, line2) abort
  if !&modifiable
    call s:err('当前缓冲区不可修改')
    return
  endif

  let l:first = a:line1
  let l:last  = a:line2
  if l:first < 1 || l:last > line('$') || l:first > l:last
    call s:err('无效的行范围')
    return
  endif

  " 只格式化部分行时，先算出选区前的括号深度，保证缩进层级正确
  let l:partial = !(l:first == 1 && l:last == line('$'))
  let l:base    = l:partial ? s:depth_before(l:first) : 0

  let l:old = getline(l:first, l:last)
  try
    let l:tokens = s:tokenize(l:old)
    let l:new    = s:layout(l:tokens, s:indent_size(), l:base, !l:partial)
  catch /^jsonfmt:/
    call s:err(substitute(v:exception, '^jsonfmt:\s*', '', ''))
    return
  endtry

  if l:new ==# l:old
    call s:info('JSON 已经是格式化状态')
    return
  endif

  let l:view = winsaveview()
  call s:replace(bufnr('%'), l:first, l:last, l:new)
  call winrestview(l:view)

  call s:info('已格式化 ' . (l:last - l:first + 1) . ' 行 JSON')
endfunction

" ---------------------------------------------------------------------------
" 内部实现
" ---------------------------------------------------------------------------

function! s:indent_size() abort
  let l:n = get(g:, 'jsonfmt_indent', 2)
  if type(l:n) != v:t_number || l:n < 0 || l:n > 16
    let l:n = 2
  endif
  return l:n
endfunction

" 词法扫描：把文本拆成 token，字符串和标量原样保留
function! s:tokenize(lines) abort
  let l:text = join(a:lines, "\n")

  " 去掉可能的 UTF-8 BOM
  if strlen(l:text) >= 3 && strpart(l:text, 0, 3) ==# "\xef\xbb\xbf"
    let l:text = strpart(l:text, 3)
  endif

  let l:tokens = []
  let l:i = 0
  let l:n = strlen(l:text)

  while l:i < l:n
    let l:c = l:text[l:i]

    if l:c ==# '"'
      " 字符串：原样保留，处理转义
      let l:start = l:i
      let l:i += 1
      let l:closed = 0
      while l:i < l:n
        let l:ch = l:text[l:i]
        if l:ch ==# '\'
          let l:i += 2
        elseif l:ch ==# '"'
          let l:i += 1
          let l:closed = 1
          break
        else
          let l:i += 1
        endif
      endwhile
      if !l:closed
        throw 'jsonfmt: 字符串缺少结束引号（第 ' . (l:start + 1) . ' 个字符附近）'
      endif
      call add(l:tokens, strpart(l:text, l:start, l:i - l:start))

    elseif l:c ==# '{' || l:c ==# '}' || l:c ==# '['
          \ || l:c ==# ']' || l:c ==# ',' || l:c ==# ':'
      call add(l:tokens, l:c)
      let l:i += 1

    elseif l:c ==# ' ' || l:c ==# "\t" || l:c ==# "\n" || l:c ==# "\r"
      let l:i += 1

    else
      " 数字 / true / false / null 等标量：原样保留
      let l:start = l:i
      while l:i < l:n
        let l:ch = l:text[l:i]
        if l:ch ==# ' ' || l:ch ==# "\t" || l:ch ==# "\n"
              \ || l:ch ==# "\r" || l:ch ==# '{' || l:ch ==# '}'
              \ || l:ch ==# '[' || l:ch ==# ']' || l:ch ==# ','
              \ || l:ch ==# ':'
          break
        endif
        let l:i += 1
      endwhile
      call add(l:tokens, strpart(l:text, l:start, l:i - l:start))
    endif
  endwhile

  if empty(l:tokens)
    throw 'jsonfmt: 没有可格式化的内容'
  endif
  return l:tokens
endfunction

" 计算指定行之前的括号深度（用于格式化选中的片段）
function! s:depth_before(first) abort
  if a:first <= 1
    return 0
  endif
  try
    let l:tokens = s:tokenize(getline(1, a:first - 1))
  catch /^jsonfmt:/
    return 0
  endtry
  let l:depth = 0
  for l:t in l:tokens
    if l:t ==# '{' || l:t ==# '['
      let l:depth += 1
    elseif l:t ==# '}' || l:t ==# ']'
      let l:depth = max([l:depth - 1, 0])
    endif
  endfor
  return l:depth
endfunction

" 排版：根据 token 生成带缩进的行
" base   : 选区之前已有的括号深度
" strict : 为真时要求括号完全配对（整份文档）
function! s:layout(tokens, indent, base, strict) abort
  let l:pad   = repeat(' ', a:indent)
  let l:base  = a:base
  let l:lines = []
  let l:cur   = repeat(l:pad, l:base)
  let l:stack = []
  let l:i     = 0
  let l:n     = len(a:tokens)

  while l:i < l:n
    let l:t = a:tokens[l:i]

    if l:t ==# '{' || l:t ==# '['
      let l:close = (l:t ==# '{') ? '}' : ']'
      let l:cur .= l:t
      " 空容器不换行：{}  []
      if l:i + 1 < l:n && a:tokens[l:i + 1] ==# l:close
        let l:cur .= l:close
        let l:i += 2
        continue
      endif
      call add(l:stack, l:close)
      call add(l:lines, l:cur)
      let l:cur = repeat(l:pad, l:base + len(l:stack))
      let l:i += 1

    elseif l:t ==# '}' || l:t ==# ']'
      if !empty(l:stack) && l:stack[-1] ==# l:t
        call remove(l:stack, -1)
      elseif empty(l:stack) && l:base > 0
        " 选中的片段从某个容器中间开始，这个闭合符号属于外层的容器
        let l:base -= 1
      else
        throw 'jsonfmt: 括号不匹配（第 ' . (len(l:lines) + 1) . ' 行附近多出 "' . l:t . '"）'
      endif
      if l:cur =~# '^\s*$'
        let l:cur = repeat(l:pad, l:base + len(l:stack)) . l:t
      else
        call add(l:lines, l:cur)
        let l:cur = repeat(l:pad, l:base + len(l:stack)) . l:t
      endif
      let l:i += 1

    elseif l:t ==# ','
      let l:cur .= ','
      call add(l:lines, l:cur)
      let l:cur = repeat(l:pad, l:base + len(l:stack))
      let l:i += 1

    elseif l:t ==# ':'
      let l:cur .= ': '
      let l:i += 1

    else
      let l:cur .= l:t
      let l:i += 1
    endif
  endwhile

  if l:cur !~# '^\s*$'
    call add(l:lines, l:cur)
  endif
  if a:strict && !empty(l:stack)
    throw 'jsonfmt: 缺少闭合符号 "' . l:stack[-1] . '"'
  endif
  return l:lines
endfunction

" 用 new 行替换缓冲区中 [first, last] 这一段
function! s:replace(bufnr, first, last, lines) abort
  if a:first == 1 && a:last == line('$')
    " 整个缓冲区：清空后重建
    silent call deletebufline(a:bufnr, 1, '$')
    call setline(1, a:lines[0])
    if len(a:lines) > 1
      call append(1, a:lines[1:])
    endif
  else
    silent call deletebufline(a:bufnr, a:first, a:last)
    call append(a:first - 1, a:lines)
  endif
endfunction

function! s:err(msg) abort
  echohl ErrorMsg
  echomsg 'jsonfmt: ' . a:msg
  echohl None
endfunction

function! s:info(msg) abort
  echomsg 'jsonfmt: ' . a:msg
endfunction

let &cpo = s:save_cpo
unlet s:save_cpo
