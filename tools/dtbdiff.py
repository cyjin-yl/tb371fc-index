#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-only
"""Compare two flattened device trees by meaning, not by phandle numbers.

    dtbdiff.py a.dtb b.dtb          # nodes and properties that differ
    dtbdiff.py --dump a.dtb         # normalized listing of one tree

Phandle references are printed as &/path/of/node, using each provider's
#*-cells to split specifiers, so two trees compiled from different sources
(or a decompiled-and-edited tree against a clean one) diff cleanly.
No dependencies beyond the Python standard library.
"""
import struct
import sys

FDT_BEGIN_NODE, FDT_END_NODE, FDT_PROP, FDT_NOP, FDT_END = 1, 2, 3, 4, 9

# property -> name of the provider's cells property (None: plain phandle list)
SPEC = {
    'clocks': '#clock-cells', 'assigned-clocks': '#clock-cells',
    'assigned-clock-parents': '#clock-cells', 'resets': '#reset-cells',
    'power-domains': '#power-domain-cells', 'phys': '#phy-cells',
    'iommus': '#iommu-cells', 'dmas': '#dma-cells', 'mboxes': '#mbox-cells',
    'interconnects': '#interconnect-cells', 'sound-dai': '#sound-dai-cells',
    'io-channels': '#io-channel-cells', 'thermal-sensors': '#thermal-sensor-cells',
    'nvmem-cells': '#nvmem-cell-cells', 'interrupts-extended': '#interrupt-cells',
    'qcom,smem-states': '#qcom,smem-state-cells', 'pwms': '#pwm-cells',
    'cooling-device': '#cooling-cells', 'operating-points-v2': None,
    'interrupt-parent': None, 'remote-endpoint': None, 'memory-region': None,
    'cpu': None, 'cpus': None, 'phy-handle': None, 'qcom,rpm-msg-ram': None,
    'trip': None, 'next-level-cache': None, 'cpu-idle-states': None,
    'domain-idle-states': None, 'required-opps': None, 'opp-shared': None,
    'syscon': None, 'qcom,bcm-voters': None,
    'qcom,freq-domain': '#freq-domain-cells', 'hwlocks': '#hwlock-cells',
    # phandle followed by a fixed number of argument cells
    'qcom,dload-mode': 1, 'qcom,ipc': 2, 'qcom,halt-regs': 3,
    'backlight': None, 'panel': None, 'sram': None, 'qcom,gmu': None,
    'drm-dsi': None, 'ports-dsi': None,
    'qcom,qmp': None, 'qcom,smem': None,
}


def parse(path):
    data = open(path, 'rb').read()
    magic, _tot, off_struct, off_strings = struct.unpack_from('>IIII', data)
    assert magic == 0xd00dfeed, path
    nodes = {}  # path -> {prop: bytes}
    stack, pos = [], off_struct
    while True:
        tok, = struct.unpack_from('>I', data, pos); pos += 4
        if tok == FDT_BEGIN_NODE:
            end = data.index(b'\0', pos)
            name = data[pos:end].decode(); pos = (end + 4) & ~3
            stack.append(name)
            p = '/' + '/'.join(s for s in stack[1:] if s)
            nodes[p] = {}
        elif tok == FDT_END_NODE:
            stack.pop()
        elif tok == FDT_PROP:
            ln, nameoff = struct.unpack_from('>II', data, pos); pos += 8
            name = data[off_strings + nameoff:data.index(b'\0', off_strings + nameoff)].decode()
            p = '/' + '/'.join(s for s in stack[1:] if s)
            nodes[p][name] = data[pos:pos + ln]; pos = (pos + ln + 3) & ~3
        elif tok == FDT_NOP:
            continue
        elif tok == FDT_END:
            break
    return nodes


def cells(b):
    return [struct.unpack_from('>I', b, i)[0] for i in range(0, len(b) - len(b) % 4, 4)]


def provider_cells(nodes, path, prop, gpio):
    key = '#gpio-cells' if gpio else SPEC.get(prop)
    if isinstance(key, int):
        return key
    if key is None:
        return 0
    v = nodes[path].get(key)
    return cells(v)[0] if v else 0


def fmt(nodes, ph, name, val):
    if name in ('phandle', 'linux,phandle'):
        return None
    if name.startswith('__') or name == 'name':
        return None
    is_gpio = name == 'gpios' or name.endswith('-gpios') or name.endswith('-gpio')
    is_ref = is_gpio or name in SPEC or name.endswith('-supply') or \
        (name.startswith('pinctrl-') and name[8:].isdigit())
    if is_ref and len(val) % 4 == 0 and val:
        out, cs, i = [], cells(val), 0
        while i < len(cs):
            tgt = ph.get(cs[i])
            if tgt is None:
                out.append('%#x' % cs[i]); i += 1; continue
            n = provider_cells(nodes, tgt, name, is_gpio)
            out.append('&' + tgt + ''.join(' %#x' % c for c in cs[i + 1:i + 1 + n]))
            i += 1 + n
        return '<' + ', '.join(out) + '>'
    if val and val[-1:] == b'\0' and all(32 <= c < 127 or c == 0 for c in val[:-1]) \
            and b'\0\0' not in val:
        return '"' + '", "'.join(val[:-1].decode().split('\0')) + '"'
    if len(val) % 4 == 0 and val:
        return '<' + ' '.join('%#x' % c for c in cells(val)) + '>'
    return '[' + val.hex() + ']'


def normalize(path):
    nodes = parse(path)
    ph = {}
    for p, props in nodes.items():
        for k in ('phandle', 'linux,phandle'):
            if k in props:
                ph[cells(props[k])[0]] = p
    out = {}
    for p, props in nodes.items():
        if p.startswith('/__'):
            continue
        out[p] = {k: s for k, v in props.items() if (s := fmt(nodes, ph, k, v)) is not None}
    return out


def main():
    if sys.argv[1] == '--dump':
        for p, props in sorted(normalize(sys.argv[2]).items()):
            print(p)
            for k, v in sorted(props.items()):
                print('\t%s = %s' % (k, v))
        return
    a, b = normalize(sys.argv[1]), normalize(sys.argv[2])
    for p in sorted(set(a) | set(b)):
        if p not in b:
            print('- ' + p); continue
        if p not in a:
            print('+ ' + p)
            for k, v in sorted(b[p].items()):
                print('+\t%s = %s' % (k, v))
            continue
        hdr = False
        for k in sorted(set(a[p]) | set(b[p])):
            va, vb = a[p].get(k), b[p].get(k)
            if va == vb:
                continue
            if not hdr:
                print('~ ' + p); hdr = True
            if va is not None:
                print('-\t%s = %s' % (k, va))
            if vb is not None:
                print('+\t%s = %s' % (k, vb))


if __name__ == '__main__':
    main()
