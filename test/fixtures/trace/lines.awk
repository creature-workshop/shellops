# A driver for lib/testing/trace/lines.awk: every whole call in a trace as
# one tab-separated line, "<pid> <syscall> <path> <result> <failed>
# <missing> <child>", so a test can read what the library reads off each
# line. Loaded after lines.awk.

{
  line = whole_line($0)
  if (line == "" || line_syscall(line) == "") {
    next
  }
  args = line_args(line)
  result = line_result(line)
  child = is_clone(line_syscall(line)) ? clone_child(result) : ""
  printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\n", \
    line_pid(line), line_syscall(line), call_path(args), result, \
    failed(result), missing(result), child
}
