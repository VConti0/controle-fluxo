# Acrescenta às definições do Roblox os tipos que as ferramentas costumam resolver por código:
# Instance.new("X") -> X, GetService("X") -> X, FindFirstChildOfClass("X") -> X? etc.
import re, sys
src = open(sys.argv[1]).read()
parent = dict(re.findall(r'^declare extern type (\w+) extends (\w+) with', src, re.M))
def is_instance(c):
    seen = set()
    while c in parent and c not in seen:
        if c == 'Instance': return True
        seen.add(c); c = parent[c]
    return c == 'Instance'
classes = sorted(c for c in parent if c != 'Instance' and is_instance(c))
new_over = ' & '.join(f'(("{c}", parent: Instance?) -> {c})' for c in classes)
old = '\tnew: ((className: string, parent: Instance?) -> Instance),'
assert old in src
src = src.replace(old, f'\tnew: {new_over} & ((className: string, parent: Instance?) -> Instance),', 1)
def overloads(line, fmt):
    global src
    assert src.count(line) == 1, line
    src = src.replace(line, '\n'.join(fmt.format(c=c) for c in classes) + '\n' + line, 1)
overloads('\tfunction GetService(self, className: string): Instance', '\tfunction GetService(self, service: "{c}"): {c}')
overloads('\tfunction FindFirstChildOfClass(self, className: string): Instance?', '\tfunction FindFirstChildOfClass(self, className: "{c}"): {c}?')
overloads('\tfunction FindFirstChildWhichIsA(self, className: string, recursive: boolean?): Instance?', '\tfunction FindFirstChildWhichIsA(self, className: "{c}", recursive: boolean?): {c}?')
overloads('\tfunction FindFirstAncestorOfClass(self, className: string): Instance?', '\tfunction FindFirstAncestorOfClass(self, className: "{c}"): {c}?')
overloads('\tfunction FindFirstAncestorWhichIsA(self, className: string): Instance?', '\tfunction FindFirstAncestorWhichIsA(self, className: "{c}"): {c}?')
open(sys.argv[2], 'w').write(src)
print(len(classes), 'classes')
