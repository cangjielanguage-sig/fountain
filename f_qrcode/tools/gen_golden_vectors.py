"""Generate f_qrcode standard tables and golden vectors.

Run from the repository root (requires segno and rmqrcode installed):
    python3 f_qrcode/tools/gen_golden_vectors.py

Reference libraries are patched in-process to follow ISO/IEC 18004:
- segno: padding bits use (8 - len % 8) % 8 so byte-aligned streams get no extra
  0x00 pad byte (ISO/IEC 18004 7.4.10).
- rmqrcode: rMQR table fixes and block interleaving fix noted below.
"""
import hashlib
import importlib.metadata
import json
import os
import sys
import types

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# rmqrcode imports PIL at package import; stub it (we never render images)
for name in ('PIL', 'PIL.Image', 'PIL.ImageDraw'):
    m = types.ModuleType(name)
    sys.modules[name] = m
sys.modules['PIL'].Image = sys.modules['PIL.Image']
sys.modules['PIL'].ImageDraw = sys.modules['PIL.ImageDraw']

import segno
from segno import consts as sc
from segno import encoder as segno_encoder


def _iso_padding_bits(buff, version, length):
    if version not in (sc.VERSION_M1, sc.VERSION_M3):
        buff.extend([0] * ((8 - (length % 8)) % 8))


segno_encoder.write_padding_bits = _iso_padding_bits
from rmqrcode import rMQR, ErrorCorrectionLevel
from rmqrcode.encoder import NumericEncoder, AlphanumericEncoder, ByteEncoder, KanjiEncoder
from rmqrcode.format.rmqr_versions import rMQRVersions
from rmqrcode.format.generator_polynomials import GeneratorPolynomials


def _gf_tables():
    exp = [0] * 512
    log = [0] * 256
    x = 1
    for i in range(255):
        exp[i] = x
        log[x] = i
        x <<= 1
        if x & 0x100:
            x ^= 0x11D
    for i in range(255, 512):
        exp[i] = exp[i - 255]
    return exp, log


_GF_EXP, _GF_LOG = _gf_tables()


def _gen_poly_exp(n):
    coeffs = [1]  # low-to-high: coefficient of x^k
    for i in range(n):
        root = _GF_EXP[i]
        new = [0] * (len(coeffs) + 1)
        for k, c in enumerate(coeffs):
            if c != 0:
                new[k] ^= _GF_EXP[(_GF_LOG[c] + _GF_LOG[root]) % 255]
            new[k + 1] ^= c
        coeffs = new
    assert coeffs[n] == 1, coeffs[n]
    return [0] + [_GF_LOG[coeffs[k]] for k in range(n - 1, -1, -1)]


# rmqrcode's table is missing some ECC lengths (e.g. 21); fill them from the RS generator and verify known ones
for _key, _val in list(GeneratorPolynomials.items()):
    assert _gen_poly_exp(_key) == list(_val), (_key, _gen_poly_exp(_key), _val)
# Fix two inconsistent entries in rmqrcode's rMQR table against ISO capacity table (segno RSYMBOL_CAPACITY):
# - R13x27 M: capacity 96 bits = 12 data codewords (1 block total 21 -> 9 ECC)
# - R17x43 M: total codewords 61, data 39 (1 block total 61 -> 22 ECC)
rMQRVersions['R13x27']['blocks'][ErrorCorrectionLevel.M] = [{'num': 1, 'c': 21, 'k': 12}]
rMQRVersions['R17x43']['blocks'][ErrorCorrectionLevel.M] = [{'num': 1, 'c': 61, 'k': 39}]
for _spec in rMQRVersions.values():
    for _lvl in (ErrorCorrectionLevel.M, ErrorCorrectionLevel.H):
        for _blk in _spec['blocks'][_lvl]:
            _n = _blk['c'] - _blk['k']
            if _n not in GeneratorPolynomials:
                GeneratorPolynomials[_n] = _gen_poly_exp(_n)

# rmqrcode's _make_final_codewords breaks out of the block loop at the first shorter block,
# dropping codewords from longer blocks. Patch it to standard interleaving (skip shorter blocks).
def _fixed_make_final_codewords(self, blocks):
    final = []
    max_data = max(b.data_length() for b in blocks)
    for i in range(max_data):
        for b in blocks:
            if i < b.data_length():
                final.append(b.get_data_at(i))
    max_ecc = max(b.ecc_length() for b in blocks)
    for i in range(max_ecc):
        for b in blocks:
            if i < b.ecc_length():
                final.append(b.get_ecc_at(i))
    return final


rMQR._make_final_codewords = _fixed_make_final_codewords

OUT = os.path.join(ROOT, 'src')


def cj_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'


def fnv1a32(text):
    data = text.encode('utf-8')
    h = 0x811C9DC5
    for b in data:
        h ^= b
        h = (h * 0x01000193) & 0xFFFFFFFF
    return h


def segno_lines(q):
    return [''.join('#' if v else '.' for v in row) for row in q.matrix]


def rmqr_lines(q):
    m = q.to_list()
    h, w = q.height(), q.width()
    assert len(m) == h + 4 and len(m[0]) == w + 4, (len(m), len(m[0]), h, w)
    inner = [row[2:2 + w] for row in m[2:2 + h]]
    return [''.join('#' if v else '.' for v in row) for row in inner]


def fp(lines):
    return fnv1a32('\n'.join(lines))


# ---------------------------------------------------------------- tables
HEADER = '''/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/
package fountain::f_qrcode
'''

ERR_LEVELS = [('L', sc.ERROR_LEVEL_L), ('M', sc.ERROR_LEVEL_M), ('Q', sc.ERROR_LEVEL_Q), ('H', sc.ERROR_LEVEL_H)]


def block_groups_cj(ec_tuple):
    parts = []
    for ec in ec_tuple:
        if isinstance(ec, dict):
            parts.append('QrBlockGroup(count: %d, total: %d, data: %d)' % (ec['num'], ec['c'], ec['k']))
        else:
            parts.append('QrBlockGroup(count: %d, total: %d, data: %d)' % (ec.num_blocks, ec.num_total, ec.num_data))
    return '[' + ', '.join(parts) + ']'


lines = [HEADER]
lines.append('''
/** 纠错分块组：count 个块，每块 total 个码字、其中 data 个数据码字。 */
class QrBlockGroup {
    let count: Int64
    let total: Int64
    let data: Int64

    init(count!: Int64, total!: Int64, data!: Int64) {
        this.count = count
        this.total = total
        this.data = data
    }
}

class QrMicroLevel {
    let ecc: ?QrEccLevel
    let groups: Array<QrBlockGroup>
    let dataBits: Int64
    let formatSymbol: Int64

    init(ecc!: ?QrEccLevel, groups!: Array<QrBlockGroup>, dataBits!: Int64, formatSymbol!: Int64) {
        this.ecc = ecc
        this.groups = groups
        this.dataBits = dataBits
        this.formatSymbol = formatSymbol
    }
}

class QrMicroSpec {
    let version: Int64
    let size: Int64
    let levels: Array<QrMicroLevel>

    init(version!: Int64, size!: Int64, levels!: Array<QrMicroLevel>) {
        this.version = version
        this.size = size
        this.levels = levels
    }
}

class QrRmqrSpec {
    let indicator: Int64
    let height: Int64
    let width: Int64
    let remainderBits: Int64
    let totalCodewords: Int64
    let dataBitsM: Int64
    let dataBitsH: Int64
    let groupsM: Array<QrBlockGroup>
    let groupsH: Array<QrBlockGroup>
    let ccNumeric: Int64
    let ccAlnum: Int64
    let ccByte: Int64
    let ccKanji: Int64

    init(
        indicator!: Int64, height!: Int64, width!: Int64, remainderBits!: Int64,
        totalCodewords!: Int64, dataBitsM!: Int64, dataBitsH!: Int64,
        groupsM!: Array<QrBlockGroup>, groupsH!: Array<QrBlockGroup>,
        ccNumeric!: Int64, ccAlnum!: Int64, ccByte!: Int64, ccKanji!: Int64
    ) {
        this.indicator = indicator
        this.height = height
        this.width = width
        this.remainderBits = remainderBits
        this.totalCodewords = totalCodewords
        this.dataBitsM = dataBitsM
        this.dataBitsH = dataBitsH
        this.groupsM = groupsM
        this.groupsH = groupsH
        this.ccNumeric = ccNumeric
        this.ccAlnum = ccAlnum
        this.ccByte = ccByte
        this.ccKanji = ccKanji
    }
}
''')

# Model 2 ECC table
lines.append('/** Model 2 分块表：索引 [version-1][eccIndex]，eccIndex 顺序 L/M/Q/H。 */')
lines.append('let QR_MODEL2_ECC: Array<Array<Array<QrBlockGroup>>> = [')
for v in range(1, 41):
    groups_by_level = []
    for name, code in ERR_LEVELS:
        groups_by_level.append(block_groups_cj(sc.ECC[v][code]))
    lines.append('    [' + ', '.join(groups_by_level) + '],')
lines.append(']')
lines.append('')

# Model 2 alignment positions
lines.append('/** Model 2 对齐图案中心坐标（版本 1..40）。 */')
lines.append('let QR_MODEL2_ALIGN: Array<Array<Int64>> = [')
for v in range(1, 41):
    if v == 1:
        pos = []
    else:
        pos = list(sc.ALIGNMENT_POS[v - 2])
    lines.append('    [' + ', '.join(str(x) for x in pos) + '],')
lines.append(']')
lines.append('')

# remainder bits
rem = []
for v in range(1, 41):
    if v in (2, 3, 4, 5, 6):
        r = 7
    elif v in (14, 15, 16, 17, 18, 19, 20, 28, 29, 30, 31, 32, 33, 34):
        r = 3
    elif v in (21, 22, 23, 24, 25, 26, 27):
        r = 4
    else:
        r = 0
    rem.append(str(r))
lines.append('/** Model 2 各版本余数位数（版本 1..40）。 */')
lines.append('let QR_MODEL2_REMAINDER: Array<Int64> = [' + ', '.join(rem) + ']')
lines.append('')

# Micro specs
lines.append('/** Micro QR 各版本参数（M1..M4）。 */')
lines.append('let QR_MICRO_SPECS: Array<QrMicroSpec> = [')
micro_meta = [
    (1, sc.VERSION_M1, 11, [('', None, 0)]),
    (2, sc.VERSION_M2, 13, [('L', sc.ERROR_LEVEL_L, 1), ('M', sc.ERROR_LEVEL_M, 2)]),
    (3, sc.VERSION_M3, 15, [('L', sc.ERROR_LEVEL_L, 3), ('M', sc.ERROR_LEVEL_M, 4)]),
    (4, sc.VERSION_M4, 17, [('L', sc.ERROR_LEVEL_L, 5), ('M', sc.ERROR_LEVEL_M, 6), ('Q', sc.ERROR_LEVEL_Q, 7)]),
]
micro_map = {
    'L': 'Some(QrEccLevel.L)', 'M': 'Some(QrEccLevel.M)', 'Q': 'Some(QrEccLevel.Q)', 'H': 'Some(QrEccLevel.H)', '': 'None'
}
for mv, vkey, size, levels in micro_meta:
    lv_parts = []
    for name, code, sym in levels:
        ecs = sc.ECC[vkey][code]
        groups = block_groups_cj(ecs)
        cap = sc.SYMBOL_CAPACITY[vkey][code]
        lv_parts.append('QrMicroLevel(ecc: %s, groups: %s, dataBits: %d, formatSymbol: %d)' % (
            micro_map[name], groups, cap, sym))
    lines.append('    QrMicroSpec(version: %d, size: %d, levels: [%s]),' % (mv, size, ', '.join(lv_parts)))
lines.append(']')
lines.append('')

# rMQR specs
lines.append('/** rMQR 32 个版本参数（ISO/IEC 23941:2022）。 */')
lines.append('let QR_RMQR_SPECS: Array<QrRmqrSpec> = [')
for key, spec in rMQRVersions.items():
    h = spec['height']
    w = spec['width']
    cc = spec['character_count_indicator_length']
    gm = block_groups_cj(spec['blocks'][ErrorCorrectionLevel.M])
    gh = block_groups_cj(spec['blocks'][ErrorCorrectionLevel.H])
    lines.append('    QrRmqrSpec(indicator: %d, height: %d, width: %d, remainderBits: %d, totalCodewords: %d, dataBitsM: %d, dataBitsH: %d, groupsM: %s, groupsH: %s, ccNumeric: %d, ccAlnum: %d, ccByte: %d, ccKanji: %d),' % (
        spec['version_indicator'], h, w, spec['remainder_bits'], spec['codewords_total'],
        spec['number_of_data_bits'][ErrorCorrectionLevel.M], spec['number_of_data_bits'][ErrorCorrectionLevel.H],
        gm, gh, cc[NumericEncoder], cc[AlphanumericEncoder], cc[ByteEncoder], cc[KanjiEncoder]))
lines.append(']')
lines.append('''
/** rMQR 对齐图案列坐标（按宽度）。 */
func qrRmqrAlignColumns(width: Int64): Array<Int64> {
    match (width) {
        case 43 => [21]
        case 59 => [19, 39]
        case 77 => [25, 51]
        case 99 => [23, 49, 75]
        case 139 => [27, 55, 83, 111]
        case _ => []
    }
}

func qrEccIndex(ecc: QrEccLevel): Int64 {
    match (ecc) {
        case QrEccLevel.L => 0
        case QrEccLevel.M => 1
        case QrEccLevel.Q => 2
        case QrEccLevel.H => 3
    }
}

func qrModel2Ecc(version: Int64, ecc: QrEccLevel): Array<QrBlockGroup> {
    QR_MODEL2_ECC[version - 1][qrEccIndex(ecc)]
}

func qrModel2Align(version: Int64): Array<Int64> {
    QR_MODEL2_ALIGN[version - 1]
}

func qrModel2Remainder(version: Int64): Int64 {
    QR_MODEL2_REMAINDER[version - 1]
}

func qrModel2CapacityBits(version: Int64, ecc: QrEccLevel): Int64 {
    var bits = 0
    for (group in qrModel2Ecc(version, ecc)) {
        bits += group.count * group.data * 8
    }
    bits
}

func qrMicroSpec(version: Int64): QrMicroSpec {
    QR_MICRO_SPECS[version - 1]
}

func qrMicroLevel(version: Int64, ecc: ?QrEccLevel): ?QrMicroLevel {
    for (level in qrMicroSpec(version).levels) {
        if (level.ecc == ecc) {
            return Some(level)
        }
    }
    None
}

func qrRmqrFind(height: Int64, width: Int64): ?QrRmqrSpec {
    for (spec in QR_RMQR_SPECS) {
        if (spec.height == height && spec.width == width) {
            return Some(spec)
        }
    }
    None
}
''')

with open(os.path.join(OUT, 'QrTables.cj'), 'w', encoding='utf-8', newline='\n') as f:
    f.write('\n'.join(lines))

# sanity anchors
assert sc.SYMBOL_CAPACITY[1][sc.ERROR_LEVEL_L] == 152
assert sc.SYMBOL_CAPACITY[40][sc.ERROR_LEVEL_L] == 23648
assert sc.SYMBOL_CAPACITY[sc.VERSION_M1][None] == 20

# ---------------------------------------------------------------- golden vectors
cases = []


def add_case(family, version_num, height, width, ecc, mode, content, expected_mask, expected_fp, mask_forced=False):
    cases.append((family, version_num, height, width, ecc, mode, content, expected_mask, expected_fp, mask_forced))


# Model 2 sweep: numeric content, all versions x levels, auto mask
for v in range(1, 41):
    for name, code in ERR_LEVELS:
        content = str(100000 + v * 10 + ['L', 'M', 'Q', 'H'].index(name))
        q = segno.make(content, version=v, error=name, micro=False, boost_error=False)
        assert int(q.version) == v and q.error == name
        add_case('qr', v, 0, 0, name, '', content, int(q.mask), fp(segno_lines(q)))

# Model 2 mode cases
mode_cases = [
    # version, ecc, mode, segno_mode, segno_encoding, segno_eci, content
    (2, 'M', 'alphanumeric', 'alphanumeric', None, False, 'HELLO WORLD'),
    (2, 'M', 'byte', 'byte', 'utf-8', False, 'fountain-qrcode'),
    (3, 'M', 'byte', 'byte', 'utf-8', False, 'fountain ünïcode'),
    (3, 'M', 'eci', 'byte', 'utf-8', True, 'fountain 二维码'),
    (1, 'M', 'kanji', 'kanji', 'shift_jis', False, '点茗'),
    (1, 'M', 'hanzi', 'hanzi', 'gb2312', False, '书读百遍'),
]
for v, name, mode, smode, senc, seci, content in mode_cases:
    q = segno.make(content, version=v, error=name, mode=smode, encoding=senc, eci=seci, micro=False, boost_error=False)
    add_case('qr', v, 0, 0, name, mode, content, int(q.mask), fp(segno_lines(q)))

# Model 2 aligned stream (v10-M numeric "1": 4 + 12 + 4 + 4 = 24 bits)
q = segno.make("1", version=10, error="M", mode="numeric", micro=False, boost_error=False)
add_case("qr", 10, 0, 0, "M", "numeric", "1", int(q.mask), fp(segno_lines(q)))

# Micro M4-L numeric "1234" (3 + 6 + 14 + 9 = 32 bits, aligned)
q = segno.make("1234", version="M4", error="L", micro=True, mode="numeric", boost_error=False)
add_case("micro", 4, 0, 0, "L", "numeric", "1234", int(q.mask), fp(segno_lines(q)))

# Model 2: versions 7/10/27/40 x L/M/Q/H x alphanumeric/byte/kanji
for v in (7, 10, 27, 40):
    for name, code in ERR_LEVELS:
        for mode, smode, senc, content in [
            ('alphanumeric', 'alphanumeric', None, 'HELLO WORLD'),
            ('byte', 'byte', 'utf-8', 'fountain'),
            ('kanji', 'kanji', 'shift_jis', '点茗'),
        ]:
            q = segno.make(content, version=v, error=name, mode=smode, encoding=senc, micro=False, boost_error=False)
            add_case('qr', v, 0, 0, name, mode, content, int(q.mask), fp(segno_lines(q)))

# Model 2 forced masks
for k in range(8):
    q = segno.make('mask-test-0123456789', version=3, error='M', mode='byte', encoding='utf-8', mask=k, micro=False, boost_error=False)
    assert int(q.mask) == k
    add_case('qr', 3, 0, 0, 'M', 'byte', 'mask-test-0123456789', k, fp(segno_lines(q)), True)

# Micro QR cases
micro_combos = {
    'M1': [(None, [('numeric', 'numeric', '12345')])],
    'M2': [
        ('L', [('numeric', 'numeric', '12345'), ('alphanumeric', 'alphanumeric', 'AB12')]),
        ('M', [('numeric', 'numeric', '12345'), ('alphanumeric', 'alphanumeric', 'AB12')]),
    ],
    'M3': [
        ('L', [('numeric', 'numeric', '12345678'), ('alphanumeric', 'alphanumeric', 'HELLO'),
               ('byte', 'byte', 'abc'), ('kanji', 'kanji', '点')]),
        ('M', [('numeric', 'numeric', '12345678'), ('alphanumeric', 'alphanumeric', 'HELLO'),
               ('byte', 'byte', 'abc'), ('kanji', 'kanji', '点')]),
    ],
    'M4': [
        ('L', [('numeric', 'numeric', '12345678'), ('alphanumeric', 'alphanumeric', 'HELLO WORLD'),
               ('byte', 'byte', 'fountain'), ('kanji', 'kanji', '点茗')]),
        ('M', [('numeric', 'numeric', '12345678'), ('alphanumeric', 'alphanumeric', 'HELLO WORLD'),
               ('byte', 'byte', 'fountain'), ('kanji', 'kanji', '点茗')]),
        ('Q', [('numeric', 'numeric', '12345678'), ('alphanumeric', 'alphanumeric', 'HELLO WORLD'),
               ('byte', 'byte', 'fountain'), ('kanji', 'kanji', '点茗')]),
    ],
}
for ver, level_modes in micro_combos.items():
    for err, mode_list in level_modes:
        for mode, smode, content in mode_list:
            kw = dict(version=ver, micro=True, mode=smode,
                      encoding=('shift_jis' if smode == 'kanji' else 'utf-8'), boost_error=False)
            if err is not None:
                kw['error'] = err
            q = segno.make(content, **kw)
            mv = int(ver[1:])
            add_case('micro', mv, 0, 0, '' if err is None else err, mode, content, int(q.mask), fp(segno_lines(q)))

# Micro forced masks
for k in range(4):
    q = segno.make('12', version='M2', error='L', micro=True, mask=k, boost_error=False)
    assert int(q.mask) == k
    add_case('micro', 2, 0, 0, 'L', 'numeric', '12', k, fp(segno_lines(q)), True)

# rMQR sweep: all 32 versions x M/H, byte mode content "12"
for key, spec in rMQRVersions.items():
    h, w = spec['height'], spec['width']
    for ename, eleg in (('M', ErrorCorrectionLevel.M), ('H', ErrorCorrectionLevel.H)):
        q = rMQR(key, eleg)
        q.add_segment('12', ByteEncoder)
        q.make()
        add_case('rmqr', 0, h, w, ename, 'byte', '12', 0, fp(rmqr_lines(q)))

# rMQR mode variants on large version
for mode, enc, content in [('numeric', NumericEncoder, '1234567890'), ('alphanumeric', AlphanumericEncoder, 'HELLO WORLD'),
                           ('byte', ByteEncoder, 'fountain'), ('kanji', KanjiEncoder, '点茗')]:
    q = rMQR('R17x139', ErrorCorrectionLevel.M)
    q.add_segment(content, enc)
    q.make()
    add_case('rmqr', 0, 17, 139, 'M', mode, content, 0, fp(rmqr_lines(q)))

# Structured append sequence
seq_content = 'STRUCTURED-APPEND-TEST-0123456789-ABCDEFGHIJK'
seq = segno.make_sequence(seq_content, error='L', version=1, mode='byte', boost_error=False)
seq = list(seq)
seq_masks = [int(q.mask) for q in seq]
seq_fps = [fp(segno_lines(q)) for q in seq]

# Explicit mixed segments (Alphanumeric "ABC1234567890" + Byte "def") reference
mixed_segs = segno_encoder.Segments()
mixed_segs.add_segment(segno_encoder.make_segment('ABC1234567890', sc.MODE_ALPHANUMERIC))
mixed_segs.add_segment(segno_encoder.make_segment('def', sc.MODE_BYTE, encoding='utf-8'))
mixed_res = segno_encoder._encode(mixed_segs, error=sc.ERROR_LEVEL_M, version=1, mask=None, eci=False, boost_error=False)
mixed_mask = int(mixed_res.mask)
mixed_fp = fp([''.join('#' if v else '.' for v in row) for row in mixed_res.matrix])

# Full-matrix representative cases
full_cases = []


def _append_full(family, version_num, height, width, ecc, mode, content, q, lines_fn):
    lines = lines_fn(q)
    mask = 0 if family == 'rmqr' else int(q.mask)
    full_cases.append((family, version_num, height, width, ecc, mode, content, mask, fp(lines), lines))


q = segno.make("100011", version=1, error="M", micro=False, boost_error=False)
_append_full("qr", 1, 0, 0, "M", "", "100011", q, segno_lines)
q = segno.make("100101", version=10, error="M", micro=False, boost_error=False)
_append_full("qr", 10, 0, 0, "M", "", "100101", q, segno_lines)
q = segno.make("12345", version="M2", error="L", micro=True, mode="numeric", boost_error=False)
_append_full("micro", 2, 0, 0, "L", "numeric", "12345", q, segno_lines)
q = segno.make("1234", version="M4", error="L", micro=True, mode="numeric", boost_error=False)
_append_full("micro", 4, 0, 0, "L", "numeric", "1234", q, segno_lines)
q = rMQR("R7x43", ErrorCorrectionLevel.M)
q.add_segment("12", ByteEncoder)
q.make()
_append_full("rmqr", 0, 7, 43, "M", "byte", "12", q, rmqr_lines)

manifest = [
    [c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[9]] for c in cases
]
manifest_hash = hashlib.sha256(
    json.dumps(manifest, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
).hexdigest()
try:
    rmqr_version = importlib.metadata.version("rmqrcode")
except Exception:
    rmqr_version = "unknown"
meta = (
    "/*\n"
    "Generated by f_qrcode/tools/gen_golden_vectors.py\n"
    "Run: python3 f_qrcode/tools/gen_golden_vectors.py\n"
    "Reference: segno %s (patched ISO/IEC 18004 7.4.10 padding), rmqrcode %s\n"
    "Input manifest SHA-256: %s\n"
    "*/" % (getattr(segno, "__version__", "unknown"), rmqr_version, manifest_hash)
)
golden_header = HEADER.replace("package fountain::f_qrcode", meta + "\npackage fountain::f_qrcode")

# ---------------------------------------------------------------- emit test data
g = [golden_header]
g.append('''
class QrGoldenCase {
    let family: String
    let versionNum: Int64
    let height: Int64
    let width: Int64
    let ecc: String
    let mode: String
    let content: String
    let expectedMask: Int64
    let expectedFingerprint: Int64
    let maskForced: Bool

    init(
        family!: String, versionNum!: Int64, height!: Int64, width!: Int64,
        ecc!: String, mode!: String, content!: String,
        expectedMask!: Int64, expectedFingerprint!: Int64, maskForced!: Bool = false
    ) {
        this.family = family
        this.versionNum = versionNum
        this.height = height
        this.width = width
        this.ecc = ecc
        this.mode = mode
        this.content = content
        this.expectedMask = expectedMask
        this.expectedFingerprint = expectedFingerprint
        this.maskForced = maskForced
    }
}

func qrFingerprint(lines: Array<String>): Int64 {
    var text = ""
    for (i in 0..lines.size) {
        if (i > 0) {
            text += "\\n"
        }
        text += lines[i]
    }
    var hash: Int64 = 0x811C9DC5
    for (b in text.toArray()) {
        hash = (hash ^ Int64(b)) & 0xFFFFFFFF
        hash = (hash * 0x01000193) & 0xFFFFFFFF
    }
    hash
}

let QR_GOLDEN_CASES: Array<QrGoldenCase> = [''')
for fam, vnum, h, w, ecc, mode, content, mask, f, forced in cases:
    extra = ', maskForced: true' if forced else ''
    g.append('    QrGoldenCase(family: %s, versionNum: %d, height: %d, width: %d, ecc: %s, mode: %s, content: %s, expectedMask: %d, expectedFingerprint: %d%s),' % (
        cj_str(fam), vnum, h, w, cj_str(ecc), cj_str(mode), cj_str(content), mask, f, extra))
g.append(']')
g.append('')
g.append('let QR_GOLDEN_SEQUENCE_CONTENT: String = %s' % cj_str(seq_content))
g.append('let QR_GOLDEN_SEQUENCE_MASKS: Array<Int64> = [%s]' % ', '.join(str(x) for x in seq_masks))
g.append('let QR_GOLDEN_SEQUENCE_FPS: Array<Int64> = [%s]' % ', '.join(str(x) for x in seq_fps))
g.append('let QR_GOLDEN_MIXED_MASK: Int64 = %d' % mixed_mask)
g.append('let QR_GOLDEN_MIXED_FP: Int64 = %d' % mixed_fp)
g.append('')
g.append('''class QrGoldenFullCase {
    let family: String
    let versionNum: Int64
    let height: Int64
    let width: Int64
    let ecc: String
    let mode: String
    let content: String
    let expectedMask: Int64
    let lines: Array<String>

    init(
        family!: String, versionNum!: Int64, height!: Int64, width!: Int64,
        ecc!: String, mode!: String, content!: String, expectedMask!: Int64, lines!: Array<String>
    ) {
        this.family = family
        this.versionNum = versionNum
        this.height = height
        this.width = width
        this.ecc = ecc
        this.mode = mode
        this.content = content
        this.expectedMask = expectedMask
        this.lines = lines
    }
}

let QR_GOLDEN_FULL_CASES: Array<QrGoldenFullCase> = [''')
for fam, vnum, h, w, ecc, mode, content, mask, f, lines in full_cases:
    line_list = ', '.join(cj_str(line) for line in lines)
    g.append('    QrGoldenFullCase(family: %s, versionNum: %d, height: %d, width: %d, ecc: %s, mode: %s, content: %s, expectedMask: %d, lines: [%s]),' % (
        cj_str(fam), vnum, h, w, cj_str(ecc), cj_str(mode), cj_str(content), mask, line_list))
g.append(']')
g.append('')

with open(os.path.join(OUT, 'QrGoldenVectors_test.cj'), 'w', encoding='utf-8', newline='\n') as f:
    f.write('\n'.join(g))

print('tables written; golden cases:', len(cases), 'sequence count:', len(seq), 'total bytes:', os.path.getsize(os.path.join(OUT, 'QrTables.cj')), os.path.getsize(os.path.join(OUT, 'QrGoldenVectors_test.cj')))
