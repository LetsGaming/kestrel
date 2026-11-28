// Turns glslang SPIR-V disassembly into a text that does not depend on id numbers, on the names of locals and functions,
// or on the declaration order of globals. Globals keep their names; types and constants are expanded in place.
// Auto assigned Location, Binding and DescriptorSet are dropped, except the location of a stage output.

const LINE = /^\s*(?:(%\S+)\s*=\s*)?(Op\w+)\s*(.*)$/;
const TOKEN = /"(?:[^"\\]|\\.)*"|\S+/g;

function parse(text) {
  const instructions = [];
  for (const line of text.split(/\r?\n/)) {
    const m = LINE.exec(line);
    if (m) instructions.push({ id: m[1] ?? null, op: m[2], args: m[3].match(TOKEN) ?? [] });
  }
  return instructions;
}

export function canonicalSpirv(text) {
  const all = parse(text);
  const names = new Map();
  const decorations = new Map();
  const memberDecorations = new Map();
  const globals = new Map();
  const functions = [];
  const header = [];
  let body = null;

  const push = (map, key, value) => map.set(key, [...(map.get(key) ?? []), value]);

  for (const ins of all) {
    const { id, op, args } = ins;
    if (op === 'OpName') names.set(args[0], args[1].slice(1, -1));
    else if (op === 'OpDecorate') push(decorations, args[0], args.slice(1).join(' '));
    else if (op === 'OpMemberDecorate') push(memberDecorations, args[0], args.slice(1).join(' '));
    else if (op === 'OpMemberName' || op === 'OpSource' || op === 'OpSourceExtension' || op === 'OpModuleProcessed') continue;
    else if (op === 'OpFunction') { body = [ins]; functions.push(body); }
    else if (op === 'OpFunctionEnd') body = null;
    else if (body) body.push(ins);
    else if (id) globals.set(id, ins);
    else header.push(ins);
  }

  const expanded = new Map();
  const functionName = new Map(functions.map(f => [f[0].id, (names.get(f[0].id) ?? '').split('(')[0]]));

  const keptDecorations = (id, storage) => (decorations.get(id) ?? [])
    .filter(d => !/^(Binding|DescriptorSet) /.test(d) && !(d.startsWith('Location ') && storage !== 'Output'))
    .sort();

  const expand = id => {
    if (expanded.has(id)) return expanded.get(id);
    const ins = globals.get(id);
    let result;
    if (!ins) result = functionName.has(id) ? `fn:${functionName.get(id)}` : id;
    else if (ins.op === 'OpExtInstImport') result = ins.args.join(' ');
    else if (ins.op === 'OpVariable') {
      const [type, storage, ...rest] = ins.args;
      const flags = [...keptDecorations(id, storage), ...(memberDecorations.get(id) ?? [])];
      result = `var(${names.get(id) ?? ''} ${storage} ${expand(type)} ${rest.map(expand).join(' ')} [${flags.join(';')}])`;
    } else {
      const flags = [...keptDecorations(id), ...(memberDecorations.get(id) ?? [])].sort();
      result = `${ins.op}(${ins.args.map(a => (a.startsWith('%') ? expand(a) : a)).join(' ')}${flags.length ? ` [${flags.join(';')}]` : ''})`;
    }
    expanded.set(id, result);
    return result;
  };

  const printFunction = lines => {
    const local = new Map();
    for (const ins of lines.slice(1)) if (ins.id) local.set(ins.id, `%${local.size}`);
    const ref = a => {
      if (!a.startsWith('%')) return a;
      return local.get(a) ?? expand(a);
    };
    const out = [`function ${functionName.get(lines[0].id)} ${lines[0].args.map(ref).join(' ')}`];
    for (const ins of lines.slice(1)) {
      const flags = ins.id ? (decorations.get(ins.id) ?? []).slice().sort() : [];
      out.push(`${ins.id ? local.get(ins.id) + ' = ' : ''}${ins.op} ${ins.args.map(ref).join(' ')}${flags.length ? ` [${flags.join(';')}]` : ''}`);
    }
    return out.join('\n');
  };

  const head = header.map(ins => {
    if (ins.op === 'OpEntryPoint') {
      const [model, fn, name, ...vars] = ins.args;
      return `${ins.op} ${model} ${expand(fn)} ${name} ${vars.map(expand).sort().join(' ')}`;
    }
    return `${ins.op} ${ins.args.map(a => (a.startsWith('%') ? expand(a) : a)).join(' ')}`;
  }).sort();

  return [...head, ...functions.map(printFunction).sort()].join('\n');
}
