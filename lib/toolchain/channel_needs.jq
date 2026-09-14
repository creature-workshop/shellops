# Every tool whose channel names a dependency, paired with the tool that
# dependency is, in the registry's key order.

# The dependency $resolver's channels name for the input tool, or nothing
# when its channel names none.
def dependency_of($resolver):
  $resolver.channels[$resolver.registry[.].channel // ""].dependency
  | select(. != null and . != "");

# The {tool, dependency} pair for the input tool.
def pair($resolver):
  . as $tool
  | dependency_of($resolver)
  | { tool: $tool, dependency: . };

. as $resolver
| [ $resolver.registry | keys[] | pair($resolver) ]
