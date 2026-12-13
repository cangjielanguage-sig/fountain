/*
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
package fountain::f_excel

import fountain::f_base.StringGenerator
import std.io.ByteBuffer
import fountain::f_zip.ZipWriter

internal let NS_MAIN: String = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
internal let NS_REL: String = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
internal let NS_PKG_REL: String = "http://schemas.openxmlformats.org/package/2006/relationships"
internal let NS_CONTENT_TYPES: String = "http://schemas.openxmlformats.org/package/2006/content-types"

internal func contentTypesXml(sheetCount: Int64): String {
    var overrides = ""
    for (i in 1..=sheetCount) {
        overrides +=
            "<Override PartName=\"/xl/worksheets/sheet${i}.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
    }
    StringGenerator("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>")
        .append("<Types xmlns=\"${NS_CONTENT_TYPES}\">")
        .append("<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>")
        .append("<Default Extension=\"xml\" ContentType=\"application/xml\"/>")
        .append("<Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>")
        .append(overrides)
        .append("</Types>")
        .toString()
}

internal func rootRelsXml(): String {
    StringGenerator("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>")
        .append("<Relationships xmlns=\"${NS_PKG_REL}\">")
        .append("<Relationship Id=\"rId1\" Type=\"${NS_REL}/officeDocument\" Target=\"xl/workbook.xml\"/>")
        .append("</Relationships>")
        .toString()
}

internal func workbookXml(sheetNames: Array<String>, date1904!: Bool = false): String {
    var sheets = ""
    for (i in 0..sheetNames.size) {
        sheets +=
            "<sheet name=\"${escapeXml(sheetNames[i])}\" sheetId=\"${i + 1}\" r:id=\"rId${i + 1}\"/>"
    }
    let pr = if (date1904) {
        "<workbookPr date1904=\"1\"/>"
    } else {
        ""
    }
    StringGenerator("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>")
        .append("<workbook xmlns=\"${NS_MAIN}\" xmlns:r=\"${NS_REL}\">")
        .append(pr)
        .append("<sheets>${sheets}</sheets></workbook>")
        .toString()
}

internal func workbookRelsXml(sheetCount: Int64): String {
    var rels = ""
    for (i in 1..=sheetCount) {
        rels +=
            "<Relationship Id=\"rId${i}\" Type=\"${NS_REL}/worksheet\" Target=\"worksheets/sheet${i}.xml\"/>"
    }
    StringGenerator("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>")
        .append("<Relationships xmlns=\"${NS_PKG_REL}\">")
        .append(rels)
        .append("</Relationships>")
        .toString()
}

/** 最小 styles.xml：cellXfs 按给定 numFmtId 顺序（索引即 s）。 */
internal func stylesXml(numFmtIds: Array<Int64>): String {
    var xfs = ""
    for (id in numFmtIds) {
        xfs += "<xf numFmtId=\"${id}\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/>"
    }
    StringGenerator("<?xml version=\"1.0\"?><styleSheet xmlns=\"${NS_MAIN}\">")
        .append("<fonts count=\"1\"><font><sz val=\"11\"/></font></fonts>")
        .append("<fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill>")
        .append("<fill><patternFill patternType=\"gray125\"/></fill></fills>")
        .append("<borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders>")
        .append("<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>")
        .append("<cellXfs count=\"${numFmtIds.size}\">${xfs}</cellXfs>")
        .append("<cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles>")
        .append("</styleSheet>")
        .toString()
}

internal func worksheetXml(rows: String): String {
    StringGenerator("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>")
        .append("<worksheet xmlns=\"${NS_MAIN}\"><sheetData>${rows}</sheetData></worksheet>")
        .toString()
}

internal func escapeXml(value: String): String {
    var out = ""
    for (r in value.runes()) {
        match (r) {
            case r'&' => out += "&amp;"
            case r'<' => out += "&lt;"
            case r'>' => out += "&gt;"
            case r'"' => out += "&quot;"
            case _ => out += r.toString()
        }
    }
    out
}

/** 用 f_zip 拼一个最小 xlsx（测试夹具）。`sheets` 按顺序对应 sheet1..N.xml。 */
internal func buildXlsx(
    sheets: Array<String>,
    names!: Array<String> = ["Sheet1"],
    parts!: Array<(String, String)> = [],
    date1904!: Bool = false,
    includeWorkbook!: Bool = true,
    includeRels!: Bool = true
): Array<Byte> {
    let out = ByteBuffer(4 * 1024 * 1024)
    let zip = ZipWriter(out)
    zip.add("[Content_Types].xml", contentTypesXml(Int64(sheets.size)).toArray())
    zip.add("_rels/.rels", rootRelsXml().toArray())
    if (includeWorkbook) {
        zip.add("xl/workbook.xml", workbookXml(names, date1904: date1904).toArray())
    }
    if (includeRels) {
        zip.add("xl/_rels/workbook.xml.rels", workbookRelsXml(Int64(sheets.size)).toArray())
    }
    for (i in 0..sheets.size) {
        zip.add("xl/worksheets/sheet${i + 1}.xml", sheets[i].toArray())
    }
    for (part in parts) {
        zip.add(part[0], part[1].toArray())
    }
    zip.close()
    out.bytes()
}
