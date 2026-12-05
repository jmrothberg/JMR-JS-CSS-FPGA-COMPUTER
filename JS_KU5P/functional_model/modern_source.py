"""Lower version-one KU5P JavaScript to ordinary native-VM source.

The ESTree parser runs at authoring time. Completion state, lexical values
and collection operations execute on the JavaScript processor.
"""

import json
import re
from pathlib import Path

DIRECTIVE = re.compile(r"""^\s*(?:"use ku5p 1"|'use ku5p 1')\s*;""")
PREFIX = "_ku_"


class Lowerer:
    def __init__(self):
        self.serial = 0
        self.scopes = [{}]
        self.locals = set()
        self.temp_count = 0
        self.loops = 0
        self.arities = {}
        self.loop_refs = []

    def unique(self, kind):
        self.serial += 1
        return f"_ku_{kind}{self.serial}"

    def temp(self):
        self.temp_count += 1
        name = f"_ku_v{self.temp_count}"
        self.locals.add(name)
        return name

    @staticmethod
    def fail(node, why):
        from .compiler import CompileError

        raise CompileError(why, node.loc.start.line)

    def binding(self, name):
        for scope in reversed(self.scopes):
            if name in scope:
                return scope[name]
        if name in ("undefined", "NaN", "Infinity") or name in self.arities:
            return name, "var"
        return name, "unknown"

    @staticmethod
    def identifiers(node, callbacks_only=False):
        def walk(n, active):
            active = active or n.type in ("FunctionExpression", "ArrowFunctionExpression")
            if active and n.type == "Identifier":
                yield n.name
            for field in vars(n).values():
                for child in field if isinstance(field, list) else [field]:
                    if getattr(child, "type", None):
                        yield from walk(child, active)
        return set(walk(node, not callbacks_only))

    def prepare(self, statements):
        scope = self.scopes[-1]
        code = []
        for node in statements:
            if node.type == "VariableDeclaration" and node.kind != "var":
                for decl in node.declarations:
                    if decl.id.type != "Identifier":
                        self.fail(
                            decl,
                            "Destructuring is unavailable in KU5P language version 1",
                        )
                    name = decl.id.name
                    if name in scope:
                        self.fail(decl, "Duplicate lexical declaration")
                    unique = self.unique("binding")
                    if any(name in refs for refs in self.loop_refs):
                        code.append(f"{unique}={{value:_ku_tdz}};")
                        scope[name] = unique + ".value", node.kind
                        self.locals.add(unique)
                        continue
                    scope[name] = unique, node.kind
                    self.locals.add(unique)
                    code.append(f"{unique}=_ku_tdz;")
        return "".join(code)

    def capture(self, node, lines):
        if node.type == "Literal":
            return self.expr(node, lines)
        value = self.expr(node, lines)
        result = self.temp()
        lines.append(f"if(!_ku_pending){{{result}={value};}}")
        return result

    def expr(self, n, out):
        t = n.type
        if t in ("FunctionExpression", "ArrowFunctionExpression"):
            if n.id:
                self.fail(n, "Named function expressions are unavailable")
            # Capture the cell identity. Sibling callbacks share writes to it.
            aliases = {}
            args = []
            for ident in sorted(self.identifiers(n)):
                name, kind = self.binding(ident)
                if name.endswith(".value"):
                    param = self.unique("cell")
                    aliases[ident] = (param + ".value", kind)
                    args.append((param, name.removesuffix(".value")))
            self.scopes.extend((aliases, {}))
            if n.body.type == "BlockStatement":
                nodes = n.body.body
            else:
                from types import SimpleNamespace

                nodes = [SimpleNamespace(type="ReturnStatement", argument=n.body)]
            body = self.unit(nodes, n.params)
            del self.scopes[-2:]
            params = [
                p.left.name if p.type == "AssignmentPattern" else p.name
                for p in n.params
            ]
            fn = "function(" + ",".join(params) + "){" + body + "}"
            if not args:
                return fn
            factory = self.temp()
            params, values = zip(*args)
            out.append(f"{factory}=function({','.join(params)}){{return {fn};}};")
            return f"{factory}({','.join(values)})"
        if t == "Literal":
            if hasattr(n, "regex") and n.regex:
                self.fail(n, "Regular expression literals require the legacy frontend")
            return json.dumps(n.value, ensure_ascii=True)
        if t == "Identifier":
            name, kind = self.binding(n.name)
            if kind == "unknown":
                return '_ku_fail("ReferenceError")'
            return f"_ku_read({name})" if kind in ("let", "const") else name
        if (
            t in ("NewExpression", "CallExpression")
            and n.callee.type == "Identifier"
            and n.callee.name == "Array"
            and self.binding("Array")[1] == "unknown"
        ):
            values = [self.capture(a, out) for a in n.arguments]
            result = self.temp()
            out.append(f"if(!_ku_pending){{{result}=_ku_array();}}")
            if len(values) == 1:
                v = values[0]
                out.append(
                    f'if(!_ku_pending){{if(typeof {v}==="number")_ku_set({result},"length",{v});else _ku_push({result},{v});}}'
                )
            else:
                for v in values:
                    out.append(f"if(!_ku_pending)_ku_push({result},{v});")
            return result
        if t in ("ArrayExpression", "ObjectExpression"):
            name = self.temp()
            is_array = t == "ArrayExpression"
            out.append(
                f"if(!_ku_pending){{{name}={'_ku_array()' if is_array else '_ku_object()'};}}"
            )
            if is_array:
                for i, item in enumerate(n.elements):
                    if item is not None:
                        val = self.capture(item, out)
                        out.append(f"if(!_ku_pending)_ku_set({name},{i},{val});")
                out.append(f"if(!_ku_pending){name}.length={len(n.elements)};")
            else:
                for prop in n.properties:
                    if prop.kind != "init" or prop.method:
                        self.fail(
                            prop, "Only ordinary object initializers are supported"
                        )
                    key = (
                        self.capture(prop.key, out)
                        if prop.computed
                        else json.dumps(
                            prop.key.name
                            if prop.key.type == "Identifier"
                            else str(prop.key.value)
                        )
                    )
                    val = self.capture(prop.value, out)
                    out.append(f"if(!_ku_pending)_ku_set({name},{key},{val});")
            return name
        if t in ("BinaryExpression", "LogicalExpression"):
            lhs = self.capture(n.left, out)
            if t == "LogicalExpression":
                branch = []
                rhs = self.capture(n.right, branch)
                test = lhs if n.operator == "&&" else "!" + lhs
                out.append(
                    f"if(!_ku_pending && {test}){{{''.join(branch)}{lhs}={rhs};}}"
                )
                return lhs
            rhs = self.capture(n.right, out)
            if n.operator in ("<", ">", "<=", ">="):
                operation = ("<", ">", "<=", ">=").index(n.operator)
                return f"_ku_order({lhs},{rhs},{operation})"
            if n.operator == "+":
                return f"_ku_add({lhs},{rhs})"
            if n.operator in ("===", "!=="):
                return ("!" if n.operator == "!==" else "") + f"_ku_same({lhs},{rhs})"
            if n.operator in ("==", "!="):
                return ("!" if n.operator == "!=" else "") + f"_ku_equal({lhs},{rhs})"
            if n.operator not in (
                "===",
                "!==",
                "<",
                ">",
                "<=",
                ">=",
                "+",
                "-",
                "*",
                "/",
                "%",
                "&",
                "|",
                "^",
                "<<",
                ">>",
                ">>>",
            ):
                self.fail(n, "Unsupported binary operator " + n.operator)
            return f"(_ku_number({lhs}){n.operator}_ku_number({rhs}))"
        if t == "ConditionalExpression":
            cond = self.capture(n.test, out)
            result = self.temp()
            for test, arm in ((cond, n.consequent), ("!" + cond, n.alternate)):
                branch = []
                expr = self.capture(arm, branch)
                out.append(
                    f"if(!_ku_pending && {test}){{{''.join(branch)}{result}={expr};}}"
                )
            return result
        if t == "UnaryExpression" and n.operator in (
            "-",
            "+",
            "!",
            "~",
            "typeof",
            "void",
        ):
            if (
                n.operator == "typeof"
                and n.argument.type == "Identifier"
                and self.binding(n.argument.name)[1] == "unknown"
            ):
                return '"undefined"'
            val = self.capture(n.argument, out)
            if n.operator == "+":
                return f"_ku_number({val})"
            if n.operator == "void":
                return "undefined"
            if n.operator == "typeof":
                return f"_ku_type({val})"
            return (
                f"({n.operator} {val})"
                if n.operator == "!"
                else f"({n.operator} _ku_number({val}))"
            )
        if t == "MemberExpression":
            obj, key = self.member(n, out)
            return f"_ku_get({obj},{key})"
        if t in ("AssignmentExpression", "UpdateExpression"):
            lhs = n.left if t == "AssignmentExpression" else n.argument
            updating = n.operator != "="
            if lhs.type == "Identifier":
                name, kind = self.binding(lhs.name)
                old = self.capture(lhs, out) if updating else None

                def store(v):
                    if kind in ("let", "const"):
                        return f'if({name}===_ku_tdz)_ku_fail("ReferenceError");' + (
                            'else _ku_fail("TypeError");'
                            if kind == "const"
                            else f"else {name}={v};"
                        )
                    return f"{name}={v};"

            elif lhs.type == "MemberExpression":
                obj, key = self.member(lhs, out)
                old = self.temp() if updating else None
                if updating:
                    out.append(f"if(!_ku_pending){old}=_ku_get({obj},{key});")

                def store(v):
                    return f"_ku_set({obj},{key},{v});"

            else:
                self.fail(lhs, "Invalid assignment target")
            rhs = self.capture(n.right, out) if t == "AssignmentExpression" else "1"
            result = self.temp()
            op = n.operator[:-1]
            if t == "UpdateExpression":
                op = "+" if n.operator == "++" else "-"
            value = rhs
            if updating:
                value = (
                    f"_ku_add({old},{rhs})" if n.operator == "+=" else f"{old}{op}{rhs}"
                )
            out.append(f"if(!_ku_pending){{{result}={value};" + store(result) + "}")
            return old if t == "UpdateExpression" and not n.prefix else result
        if (
            t == "NewExpression"
            and n.callee.type == "Identifier"
            and n.callee.name in ("Error", "TypeError", "RangeError", "ReferenceError")
        ):
            args = [self.capture(a, out) for a in n.arguments]
            return (
                "{name:"
                + json.dumps(n.callee.name)
                + ",message:"
                + (args[0] if args else '""')
                + "}"
            )
        if (
            t == "NewExpression"
            and n.callee.type == "Identifier"
            and n.callee.name in self.arities
        ):
            args = [self.capture(a, out) for a in n.arguments]
            return "new " + n.callee.name + "(" + ",".join(args) + ")"
        if (
            t == "NewExpression"
            and n.callee.type == "Identifier"
            and n.callee.name == "Uint8Array"
            and len(n.arguments) == 1
        ):
            length = self.capture(n.arguments[0], out)
            return f"_ku_bytes({length})"
        if t == "CallExpression":
            callee = n.callee
            if callee.type == "Identifier":
                target = self.binding(callee.name)[0]
                args = [self.capture(a, out) for a in n.arguments]
                args += ["undefined"] * max(0, self.arities.get(target, 0) - len(args))
                return target + "(" + ",".join(args) + ")"
            if callee.type == "MemberExpression" and callee.computed:
                target = self.capture(callee, out)
                args = [self.capture(a, out) for a in n.arguments]
                return target + "(" + ",".join(args) + ")"
            if callee.type == "MemberExpression" and not callee.computed:
                meth = callee.property.name
                if (
                    callee.object.type == "Identifier"
                    and callee.object.name == "Array"
                    and meth == "isArray"
                ):
                    args = [self.capture(a, out) for a in n.arguments]
                    return f"_ku_isArray({args[0] if args else 'undefined'})"
                if callee.object.type == "Identifier" and callee.object.name in (
                    "Math",
                    "Number",
                    "console",
                ):
                    args = [self.capture(a, out) for a in n.arguments]
                    return callee.object.name + "." + meth + "(" + ",".join(args) + ")"
                recv = self.capture(callee.object, out)
                args = [self.capture(a, out) for a in n.arguments]
                if (
                    meth in ("map", "filter", "some", "every", "findIndex")
                    and len(args) == 1
                ):
                    mode = ("map", "filter", "some", "every", "findIndex").index(meth)
                    return f"_ku_iter({recv},{args[0]},{mode})"
                if meth == "join":
                    separator = args[0] if args else json.dumps(",")
                    return f"_ku_join({recv},{separator})"
                if meth == "push":
                    for val in args:
                        out.append(f"if(!_ku_pending)_ku_push({recv},{val});")
                    return f"{recv}.length"
                if meth in ("at", "includes", "pop"):
                    arity = {"at": 1, "includes": 2, "pop": 0}[meth]
                    args = (args + ["undefined"] * arity)[:arity]
                    return "_ku_" + meth + "(" + ",".join([recv] + args) + ")"
                self.fail(n, "Method unavailable in KU5P language version 1: " + meth)
        self.fail(n, "Unsupported KU5P language construct: " + t)

    def member(self, n, out):
        obj = self.capture(n.object, out)
        key = (
            self.capture(n.property, out) if n.computed else json.dumps(n.property.name)
        )
        return obj, key

    def statements(self, nodes):
        return self.prepare(nodes) + "".join(
            "if(!_ku_pending && !_ku_flow){" + self.statement(n) + "}"
            for n in nodes
            if n.type != "FunctionDeclaration"
        )

    def block(self, n):
        for child in n.body:
            if child.type == "FunctionDeclaration":
                self.fail(child, "Block function declarations are unavailable")
        self.scopes.append({})
        result = self.statements(n.body)
        self.scopes.pop()
        return result

    def statement(self, n):
        prior = self.temp_count
        result = self.emit_statement(n)
        self.temp_count = prior
        return result

    def emit_statement(self, n):
        out = []
        t = n.type
        if t == "BlockStatement":
            return self.block(n)
        if t == "EmptyStatement":
            return ""
        if t == "ExpressionStatement":
            value = self.expr(n.expression, out)
            out.append(f"if(!_ku_pending){{{value};}}")
        elif t == "VariableDeclaration":
            for d in n.declarations:
                if d.id.type != "Identifier":
                    self.fail(d, "Only named declarations are supported")
                name, kind = self.binding(d.id.name)
                if n.kind == "var":
                    name = d.id.name
                    self.locals.add(name)
                if d.init or n.kind != "var":
                    val = self.capture(d.init, out) if d.init else "undefined"
                    out.append(f"if(!_ku_pending){name}={val};")
        elif t == "IfStatement":
            cond = self.capture(n.test, out)
            out.append(
                f"if(!_ku_pending){{if({cond}){{{self.statement(n.consequent)}}}"
                + ("else{" + self.statement(n.alternate) + "}" if n.alternate else "")
                + "}"
            )
        elif t in ("WhileStatement", "ForStatement"):
            self.scopes.append({})
            self.loop_refs.append(self.identifiers(n, callbacks_only=True))
            if t == "ForStatement" and n.init:
                if n.init.type == "VariableDeclaration":
                    out += [self.prepare([n.init]), self.statement(n.init)]
                else:
                    out.append(self.expr(n.init, out) + ";")
            # Initializer closures retain the initial environment. The test and
            # body use its copy; the update runs in the next iteration's copy.
            clones = "".join(
                f"{name.removesuffix('.value')}={{value:{name}}};"
                for name, kind in self.scopes[-1].values()
                if name.endswith(".value") and kind == "let"
            )
            out.append(clones)
            body = []
            if n.test:
                cond = self.capture(n.test, body)
                body.append(f"if(_ku_pending || !{cond})break;")
            self.loops += 1
            body.append(self.statement(n.body))
            self.loops -= 1
            body.append("if(_ku_flow===3)_ku_flow=0;")
            if clones:
                body.append("if(!_ku_pending && !_ku_flow){" + clones + "}")
            if t == "ForStatement" and n.update:
                step = []
                val = self.expr(n.update, step)
                body.append(
                    "if(!_ku_pending && !_ku_flow){" + "".join(step) + val + ";}"
                )
            out.append(
                "while(!_ku_pending && !_ku_flow){"
                + "".join(body)
                + "}if(_ku_flow===2)_ku_flow=0;"
            )
            self.scopes.pop()
            self.loop_refs.pop()
        elif t in ("BreakStatement", "ContinueStatement"):
            if not self.loops or n.label:
                self.fail(n, "Labelled completion is unavailable")
            out.append("_ku_flow=" + ("2;" if t == "BreakStatement" else "3;"))
        elif t == "ReturnStatement":
            val = self.capture(n.argument, out) if n.argument else "undefined"
            out.append(f"if(!_ku_pending){{_ku_result={val};_ku_flow=1;}}")
        elif t == "ThrowStatement":
            val = self.capture(n.argument, out)
            out.append(f"if(!_ku_pending){{_ku_error={val};_ku_pending=true;}}")
        elif t == "TryStatement":
            out.append(self.block(n.block))
            if n.handler:
                name = self.unique("catch")
                self.locals.add(name)
                self.scopes.append({n.handler.param.name: (name, "var")})
                out.append(
                    f"if(_ku_pending){{{name}=_ku_error;_ku_error=undefined;_ku_pending=false;"
                    + self.block(n.handler.body)
                    + "}"
                )
                self.scopes.pop()
            if n.finalizer:
                p, e, f = self.temp(), self.temp(), self.temp()
                out.append(
                    f"{p}=_ku_pending;{e}=_ku_error;{f}=_ku_flow;_ku_pending=false;_ku_flow=0;"
                )
                out.append(self.block(n.finalizer))
                out.append(
                    f"if(!_ku_pending && !_ku_flow){{_ku_pending={p};_ku_error={e};_ku_flow={f};}}"
                )
        else:
            self.fail(n, "Unsupported KU5P statement: " + t)
        return "".join(out)

    def unit(self, nodes, params=(), top=False):
        previous = self.locals
        outer_temps = self.temp_count
        self.temp_count = 0
        self.locals = set()
        init = []
        names = []

        # Var and function declarations belong to this call, including vars
        # inside nested blocks. Nested functions own their own declarations.
        def hoist(node):
            if node.type == "FunctionDeclaration":
                self.scopes[-1][node.id.name] = (node.id.name, "var")
                return
            if node.type in ("ArrowFunctionExpression", "FunctionExpression"):
                return
            if node.type == "VariableDeclaration" and node.kind == "var":
                for d in node.declarations:
                    if d.id.type == "Identifier":
                        self.scopes[-1][d.id.name] = (d.id.name, "var")
            for value in vars(node).values():
                for child in value if isinstance(value, list) else [value]:
                    if getattr(child, "type", None):
                        hoist(child)

        for node in nodes:
            hoist(node)
        for param in params:
            p = param.left if param.type == "AssignmentPattern" else param
            if p.type != "Identifier":
                self.fail(p, "Only named parameters are supported")
            names.append(p.name)
            self.scopes[-1][p.name] = p.name, "var"
            if param.type == "AssignmentPattern":
                assignments = []
                v = self.expr(param.right, assignments)
                init.append(
                    f"if(!_ku_pending && {p.name}===undefined){{"
                    + "".join(assignments)
                    + f"{p.name}={v};}}"
                )
        nested = [node for node in nodes if node.type == "FunctionDeclaration"]
        if nested and not top:
            self.fail(
                nested[0],
                "Nested named declarations are unavailable. Use a function expression",
            )
        body = self.statements(nodes)
        declarations = sorted(self.locals - set(names))
        self.locals = previous
        self.temp_count = outer_temps
        return (
            "var _ku_flow=0,_ku_result"
            + ("," + ",".join(declarations) if declarations else "")
            + ";"
            + "".join(init)
            + body
            + ("if(_ku_pending)runtimeFault(3);" if top else "return _ku_result;")
        )

    def lower(self, tree):
        nodes = tree.body

        # The runtime namespace cannot collide with a source binding.
        def names(x):
            if isinstance(x, list):
                for e in x:
                    names(e)
            elif isinstance(x, dict):
                if x.get("type") == "Identifier" and x["name"].startswith(PREFIX):
                    raise ValueError("Identifiers beginning with _ku_ are reserved")
                for v in x.values():
                    names(v)

        names(tree.toDict())
        funcs = [n for n in nodes if n.type == "FunctionDeclaration"]
        self.arities = {n.id.name: len(n.params) for n in funcs}
        # Resolve globals before compiling function bodies, including top-level
        # lexical bindings whose initialization happens after declarations.
        top = self.unit(nodes, top=True)
        code = []
        for n in funcs:
            self.scopes.append({})
            body = self.unit(n.body.body, n.params)
            self.scopes.pop()
            params = [
                p.left.name if p.type == "AssignmentPattern" else p.name
                for p in n.params
            ]
            code.append(f"function {n.id.name}({','.join(params)}){{{body}}}")
        application = "\n".join(code) + "\n" + top
        library = Path(__file__).with_name("modern_runtime.js").read_text()
        # Emit reachable helpers only. Each declaration begins at column zero.
        parts = re.split(r"(?=^function _ku_)", library, flags=re.M)
        declarations = {
            re.match(r"function (\w+)", p)[1]: p
            for p in parts
            if p.startswith("function ")
        }
        reached = set()

        def visit(body):
            for name in re.findall(r"\b(_ku_\w+)\s*\(", body):
                if name in declarations and name not in reached:
                    reached.add(name)
                    visit(declarations[name])

        visit(application)
        shared = parts[0] + "\n"
        if "_ku_set" in reached or "_ku_bytes" in reached:
            shared += "if((toolbox(0,0,0,0)&28672)!==28672)runtimeFault(5);\n"

        return (
            shared
            + "\n".join(p for name, p in declarations.items() if name in reached)
            + "\n"
            + application
        )


def lower_source(source):
    if not DIRECTIVE.match(source):
        return source
    import esprima

    tree = esprima.parseScript(source, loc=True)
    # A numeric script with only declared vars and native arithmetic already
    # has the requested semantics. Preserve its exact instruction stream.
    if numeric_script(tree.toDict()["body"][1:]):
        return source[DIRECTIVE.match(source).end() :]
    return Lowerer().lower(tree)


def numeric_script(statements):
    declared = set()
    used = set()
    allowed = {
        "VariableDeclaration",
        "VariableDeclarator",
        "ExpressionStatement",
        "ForStatement",
        "WhileStatement",
        "IfStatement",
        "BlockStatement",
        "EmptyStatement",
        "Identifier",
        "Literal",
        "AssignmentExpression",
        "UpdateExpression",
        "BinaryExpression",
        "UnaryExpression",
    }

    def numeric(node):
        if isinstance(node, list):
            return all(numeric(e) for e in node)
        if not isinstance(node, dict):
            return True
        kind = node.get("type")
        if kind not in allowed:
            return False
        if kind == "Literal":
            return type(node["value"]) in (int, float)
        if kind == "VariableDeclaration" and node["kind"] != "var":
            return False
        if kind == "VariableDeclarator":
            if node["id"]["type"] != "Identifier" or not node.get("init"):
                return False
            declared.add(node["id"]["name"])
        if kind == "Identifier":
            used.add(node["name"])
        if (
            kind in ("AssignmentExpression", "UpdateExpression")
            and node.get("left", node.get("argument", {})).get("type") != "Identifier"
        ):
            return False
        if kind == "BinaryExpression" and node["operator"] not in (
            "+",
            "-",
            "*",
            "<",
            ">",
            "|",
            "&",
            "^",
            "<<",
            ">>",
            ">>>",
        ):
            return False
        if kind == "UnaryExpression" and node["operator"] not in ("-", "~"):
            return False
        return all(
            numeric(v)
            for k, v in node.items()
            if k != "loc" and isinstance(v, (list, dict))
        )

    return numeric(statements) and used <= declared
