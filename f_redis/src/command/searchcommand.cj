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
package fountain::f_redis.command

import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_data.json.JsonValue
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.value.*


public interface SearchCommand {
    func ftAggregate(index: String, query: String, verbatim!: Bool, counts!: Array<(String, String)>, timeout!: ?Duration, loadall!: Bool, groupbyNargs!: ?Int64, propertys!: Array<String>, reduceToken!: Bool, count!: Bool, countDistinct!: Bool, countDistinctish!: Bool, sum!: Bool, min!: Bool, max!: Bool, avg!: Bool, stddev!: Bool, quantile!: Bool, tolist!: Bool, firstValue!: Bool, randomSample!: Bool, nargs!: ?Int64, args!: Array<String>, collectToken!: Bool, nargs2!: ?Int64, fieldsFields!: Array<String>, fieldsall!: Bool, sortbyToken!: Bool, nargs3!: ?Int64, fields!: Array<(String, String)>, limitToken!: Bool, offset!: ?Int64, count2!: ?Int64, distinct!: Bool, asCmdName!: ?String, sortbyNargs!: ?Int64, propertys2!: Array<(String, String)>, maxNum!: ?Int64, expressions!: Array<(String, String)>, limit!: Bool, offset2!: ?Int64, num!: ?Int64, filter!: ?String, withcursor!: Bool, countReadSize!: ?Int64, maxidleIdleTime!: ?Int64, params!: Bool, nargs4!: ?Int64, names!: Array<(String, String)>, dialect!: ?Int64): ArrayList<HashMap<String, String>>
    func ftAliasadd(alias: String, index: String): Bool
    func ftAliasdel(alias: String): Bool
    func ftAliaslist(index: String): ArrayList<String>
    func ftAliasupdate(alias: String, index: String): Bool
    func ftAlter(index: String, field: String, options: String, skipinitialscan!: Bool, schema!: Bool, add!: Bool): Bool
    func ftConfigGet(option: String): HashMap<String, String>
    func ftConfigHelp(option: String): HashMap<String, String>
    func ftConfigSet(option: String, value: String): Bool
    func ftCreate(index: String, fieldName: String, hash!: Bool, json!: Bool, enable!: Bool, disable!: Bool, prefixs!: Array<String>, filter!: ?String, languageDefaultLang!: ?String, languageFieldLangAttribute!: ?String, scoreDefaultScore!: ?Float64, scoreFieldScoreAttribute!: ?String, payloadFieldPayloadAttribute!: ?String, maxtextfields!: Bool, temporarySeconds!: ?Float64, nooffsets!: Bool, nohl!: Bool, nofields!: Bool, nofreqs!: Bool, stopwordsStopwords!: Array<String>, skipinitialscan!: Bool, schema!: Bool, asCmdAlias!: ?String, text!: Bool, tag!: Bool, numeric!: Bool, geo!: Bool, geoshape!: Bool, vector!: Bool, withsuffixtrie!: Bool, iNDEXEMPTY!: Bool, indexmissing!: Bool, sortable!: Bool, uNF!: Bool, noindex!: Bool): Bool
    func ftCursorDel(index: String, cursorId: Int64): Int64
    func ftCursorRead(index: String, cursorId: Int64, countReadSize!: ?Int64): PendingReply
    func ftDictadd(dict: String, terms: Array<String>): Int64
    func ftDictdel(dict: String, terms: Array<String>): Int64
    func ftDictdump(dict: String): ArrayList<String>
    func ftDropindex(index: String, ddDeleteDocs!: Bool): Bool
    func ftExplain(index: String, query: String, dialect!: ?Int64): String
    func ftExplaincli(index: String, query: String, dialect!: ?Int64): ArrayList<String>
    func ftHybrid(index: String, query: String, field: String, vector: String, search!: Bool, scorer!: ?String, yieldScoreAs!: ?String, vsim!: Bool, knn!: Bool, count!: ?Int64, k!: ?Int64, efRuntime!: ?Int64, rerank!: ?String, shardKRatio!: ?Float64, yieldScoreAs2!: ?String, range!: Bool, count2!: ?Int64, radius!: ?Float64, epsilon!: ?Float64, rerank2!: ?String, yieldScoreAs3!: ?String, filterCount!: ?Int64, filterExpression!: ?String, filterAdhoc!: Bool, batches!: Bool, batchSizeValue!: ?Int64, combine!: Bool, rrf!: Bool, count3!: ?Int64, constant!: ?Float64, window!: ?Int64, linear!: Bool, count4!: ?Int64, alpha!: ?Float64, beta!: ?Float64, window2!: ?Int64, yieldScoreAs4!: ?String, limit!: Bool, offset!: ?Int64, num!: ?Int64, sortby!: ?String, asc!: Bool, desc!: Bool, nosort!: Bool, explainscore!: Bool, params!: Bool, nargs!: ?Int64, names!: Array<(String, String)>, timeout!: ?Duration, format!: ?String, counts!: Array<(String, String)>, loadall!: Bool, groupby!: Bool, nproperties!: ?Int64, propertys!: Array<String>, reduceToken!: Bool, count5!: Bool, countDistinct!: Bool, countDistinctish!: Bool, sum!: Bool, min!: Bool, max!: Bool, avg!: Bool, stddev!: Bool, quantile!: Bool, tolist!: Bool, firstValue!: Bool, randomSample!: Bool, nargs2!: ?Int64, args!: Array<String>, collectToken!: Bool, nargs3!: ?Int64, fieldsFields!: Array<String>, fieldsall!: Bool, sortbyToken!: Bool, nargs4!: ?Int64, fields!: Array<(String, String)>, limitToken!: Bool, offset2!: ?Int64, count6!: ?Int64, distinct!: Bool, asCmdName!: ?String, expressions!: Array<(String, String)>, filter!: ?String): PendingReply
    func ftInfo(index: String): HashMap<String, String>
    func ftProfile(index: String, query: String, search!: Bool, aggregate!: Bool, hybrid!: Bool, limited!: Bool, queryword!: Bool): PendingReply
    func ftSearch(index: String, query: String, nocontent!: Bool, verbatim!: Bool, nostopwords!: Bool, withscores!: Bool, withpayloads!: Bool, withsortkeys!: Bool, filterNumericField!: ?String, min!: ?Float64, max!: ?Float64, geofilterGeoField!: ?String, lon!: ?Float64, lat!: ?Float64, radius!: ?Float64, m!: Bool, km!: Bool, mi!: Bool, ft!: Bool, counts!: Array<(String, String)>, counts2!: Array<(String, String)>, counts3!: Array<(String, String)>, summarize!: Bool, counts4!: Array<(String, String)>, fragsNum!: ?Int64, lenFragsize!: ?Int64, separator!: ?String, highlight!: Bool, counts5!: Array<(String, String)>, tags!: Bool, openCmd!: ?String, close!: ?String, slop!: ?Int64, timeout!: ?Duration, inorder!: Bool, language!: ?String, expander!: ?String, scorer!: ?String, explainscore!: Bool, payload!: ?String, sortby!: ?String, asc!: Bool, desc!: Bool, limit!: Bool, offset!: ?Int64, num!: ?Int64, params!: Bool, nargs!: ?Int64, names!: Array<(String, String)>, dialect!: ?Int64): SearchResult
    func ftSpellcheck(index: String, query: String, distance!: ?Int64, termsInclude!: Bool, termsExclude!: Bool, termsDictionary!: ?String, terms!: Array<String>, dialect!: ?Int64): PendingReply
    func ftSugadd(key: String, string: String, score: Float64, incr!: Bool, payload!: ?String): PendingReply
    func ftSugdel(key: String, string: String): PendingReply
    func ftSugget(key: String, prefix: String, fuzzy!: Bool, withscores!: Bool, withpayloads!: Bool, max!: ?Int64): PendingReply
    func ftSuglen(key: String): PendingReply
    func ftSyndump(index: String): PendingReply
    func ftSynupdate(index: String, synonymGroupId: String, terms: Array<String>, skipinitialscan!: Bool): Bool
    func ftTagvals(index: String, fieldName: String): String
    func ftAliasaddifnx(alias: String, index: String): Bool
    func ftAliasdelifx(alias: String): Bool
    func ftAlterifnx(index: String, field: String, options: String, skipinitialscan!: Bool, schema!: Bool, add!: Bool): Bool
    func ftCreateifnx(index: String, fieldName: String, hash!: Bool, json!: Bool, enable!: Bool, disable!: Bool, prefixs!: Array<String>, filter!: ?String, languageDefaultLang!: ?String, languageFieldLangAttribute!: ?String, scoreDefaultScore!: ?Float64, scoreFieldScoreAttribute!: ?String, payloadFieldPayloadAttribute!: ?String, maxtextfields!: Bool, temporarySeconds!: ?Float64, nooffsets!: Bool, nohl!: Bool, nofields!: Bool, nofreqs!: Bool, stopwordsStopwords!: Array<String>, skipinitialscan!: Bool, schema!: Bool, asCmdAlias!: ?String, text!: Bool, tag!: Bool, numeric!: Bool, geo!: Bool, geoshape!: Bool, vector!: Bool, withsuffixtrie!: Bool, iNDEXEMPTY!: Bool, indexmissing!: Bool, sortable!: Bool, uNF!: Bool, noindex!: Bool): Bool
    func ftDropindexifx(index: String, ddDeleteDocs!: Bool): Bool
    func ftList(withclusterstate!: Bool): ArrayList<String>
    func ftConfigGetLegacy(option: String): HashMap<String, String>
    func ftConfigHelpLegacy(option: String): HashMap<String, String>
    func ftConfigSetLegacy(option: String, value: String): Bool
}
