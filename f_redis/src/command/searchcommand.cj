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
    func ftAggregate(index: String, query: String, verbatim!: Bool, counts!: Array<(String, String)>, timeout!: ?Duration, loadall!: Bool, groupbyNargs!: ?Int64, propertys!: Array<String>, reduceCount!: Bool, reduceCountDistinct!: Bool, reduceCountDistinctish!: Bool, reduceSum!: Bool, reduceMin!: Bool, reduceMax!: Bool, reduceAvg!: Bool, reduceStddev!: Bool, reduceQuantile!: Bool, reduceTolist!: Bool, reduceFirstValue!: Bool, reduceRandomSample!: Bool, reduceNargs!: ?Int64, reduceArgs!: Array<String>, collectNargs!: ?Int64, fieldsFields!: Array<String>, collectFieldsall!: Bool, sortbyNargs!: ?Int64, sortbyField!: ?String, sortbyAsc!: Bool, sortbyDesc!: Bool, limitOffset!: ?Int64, limitCount!: ?Int64, collectDistinct!: Bool, reduceAsCmdName!: ?String, sortbyNargs2!: ?Int64, property!: ?String, asc!: Bool, desc!: Bool, maxNum!: ?Int64, asCmdName!: ?String, limitOffset2!: ?Int64, limitNum!: ?Int64, filter!: ?String, withcursorCountReadSize!: ?Int64, withcursorMaxidleIdleTime!: ?Int64, paramsNargs!: ?Int64, paramsNames!: Array<(String, String)>, dialect!: ?Int64): ArrayList<HashMap<String, String>>
    func ftAliasadd(alias: String, index: String): Bool
    func ftAliasdel(alias: String): Bool
    func ftAliaslist(index: String): ArrayList<String>
    func ftAliasupdate(alias: String, index: String): Bool
    func ftAlter(index: String, field: String, options: String, skipinitialscan!: Bool, schema!: Bool, add!: Bool): Bool
    func ftConfigGet(option: String): HashMap<String, String>
    func ftConfigHelp(option: String): HashMap<String, String>
    func ftConfigSet(option: String, value: String): Bool
    func ftCreate(index: String, fieldName: String, hash!: Bool, json!: Bool, enable!: Bool, disable!: Bool, prefixs!: Array<String>, filter!: ?String, languageDefaultLang!: ?String, languageFieldLangAttribute!: ?String, scoreDefaultScore!: ?Float64, scoreFieldScoreAttribute!: ?String, payloadFieldPayloadAttribute!: ?String, maxtextfields!: Bool, temporarySeconds!: ?Float64, nooffsets!: Bool, nohl!: Bool, nofields!: Bool, nofreqs!: Bool, stopwordsStopwords!: Array<String>, skipinitialscan!: Bool, schema!: Bool, asCmdAlias!: ?String, text!: Bool, tag!: Bool, numeric!: Bool, geo!: Bool, geoshape!: Bool, vector!: Bool, withsuffixtrie!: Bool, indexempty!: Bool, indexmissing!: Bool, sortableUNF!: Bool, noindex!: Bool): Bool
    func ftCursorDel(index: String, cursorId: Int64): Int64
    func ftCursorRead(index: String, cursorId: Int64, countReadSize!: ?Int64): PendingReply
    func ftDictadd(dict: String, terms: Array<String>): Int64
    func ftDictdel(dict: String, terms: Array<String>): Int64
    func ftDictdump(dict: String): ArrayList<String>
    func ftDropindex(index: String, ddDeleteDocs!: Bool): Bool
    func ftExplain(index: String, query: String, dialect!: ?Int64): String
    func ftExplaincli(index: String, query: String, dialect!: ?Int64): ArrayList<String>
    func ftHybrid(index: String, searchQuery: String, vsimField: String, vsimVector: String, searchScorer!: ?String, searchYieldScoreAs!: ?String, knnCount!: ?Int64, knnK!: ?Int64, knnEfRuntime!: ?Int64, knnRerank!: ?String, knnShardKRatio!: ?Float64, knnYieldScoreAs!: ?String, rangeCount!: ?Int64, rangeRadius!: ?Float64, rangeEpsilon!: ?Float64, rangeRerank!: ?String, rangeYieldScoreAs!: ?String, filterCount!: ?Int64, filterExpression!: ?String, filterAdhoc!: Bool, batchesBatchSizeValue!: ?Int64, rrfCount!: ?Int64, rrfConstant!: ?Float64, rrfWindow!: ?Int64, linearCount!: ?Int64, linearAlpha!: ?Float64, linearBeta!: ?Float64, linearWindow!: ?Int64, combineYieldScoreAs!: ?String, limitOffset!: ?Int64, limitNum!: ?Int64, sortby!: ?String, asc!: Bool, desc!: Bool, nosort!: Bool, explainscore!: Bool, paramsNargs!: ?Int64, paramsNames!: Array<(String, String)>, timeout!: ?Duration, format!: ?String, counts!: Array<(String, String)>, loadall!: Bool, groupbyPropertys!: Array<String>, reduceCount!: Bool, reduceCountDistinct!: Bool, reduceCountDistinctish!: Bool, reduceSum!: Bool, reduceMin!: Bool, reduceMax!: Bool, reduceAvg!: Bool, reduceStddev!: Bool, reduceQuantile!: Bool, reduceTolist!: Bool, reduceFirstValue!: Bool, reduceRandomSample!: Bool, reduceNargs!: ?Int64, reduceArgs!: Array<String>, collectNargs!: ?Int64, fieldsFields!: Array<String>, collectFieldsall!: Bool, sortbyNargs!: ?Int64, sortbyField!: ?String, sortbyAsc!: Bool, sortbyDesc!: Bool, limitOffset2!: ?Int64, limitCount!: ?Int64, collectDistinct!: Bool, reduceAsCmdName!: ?String, asCmdName!: ?String, filter!: ?String): PendingReply
    func ftInfo(index: String): HashMap<String, String>
    func ftProfile(index: String, query: String, search!: Bool, aggregate!: Bool, hybrid!: Bool, limited!: Bool, queryword!: Bool): PendingReply
    func ftSearch(index: String, query: String, nocontent!: Bool, verbatim!: Bool, nostopwords!: Bool, withscores!: Bool, withpayloads!: Bool, withsortkeys!: Bool, filters!: Array<(String, Float64, Float64)>, geofilterGeoField!: ?String, lon!: ?Float64, lat!: ?Float64, radius!: ?Float64, m!: Bool, km!: Bool, mi!: Bool, ft!: Bool, counts!: Array<(String, String)>, counts2!: Array<(String, String)>, returnCmdCount!: ?String, identifiers!: Array<(String, String)>, summarizeCounts!: Array<(String, String)>, summarizeFragsNum!: ?Int64, summarizeLenFragsize!: ?Int64, summarizeSeparator!: ?String, highlightCounts!: Array<(String, String)>, tagsOpen!: ?String, tagsClose!: ?String, slop!: ?Int64, timeout!: ?Duration, inorder!: Bool, language!: ?String, expander!: ?String, scorer!: ?String, explainscore!: Bool, payload!: ?String, sortby!: ?String, asc!: Bool, desc!: Bool, limitOffset!: ?Int64, limitNum!: ?Int64, paramsNargs!: ?Int64, paramsNames!: Array<(String, String)>, dialect!: ?Int64): SearchResult
    func ftSpellcheck(index: String, query: String, distance!: ?Int64, termsInclude!: Bool, termsExclude!: Bool, termsDictionary!: ?String, terms!: Array<String>, dialect!: ?Int64): PendingReply
    func ftSugadd(key: String, string: String, score: Float64, incr!: Bool, payload!: ?String): PendingReply
    func ftSugdel(key: String, string: String): PendingReply
    func ftSugget(key: String, prefix: String, fuzzy!: Bool, withscores!: Bool, withpayloads!: Bool, max!: ?Int64): PendingReply
    func ftSuglen(key: String): PendingReply
    func ftSyndump(index: String): PendingReply
    func ftSynupdate(index: String, synonymGroupId: String, terms: Array<String>, skipinitialscan!: Bool): Bool
    func ftTagvals(index: String, fieldName: String): ArrayList<String>
    func ftAliasaddifnx(alias: String, index: String): Bool
    func ftAliasdelifx(alias: String): Bool
    func ftAlterifnx(index: String, field: String, options: String, skipinitialscan!: Bool, schema!: Bool, add!: Bool): Bool
    func ftCreateifnx(index: String, fieldName: String, hash!: Bool, json!: Bool, enable!: Bool, disable!: Bool, prefixs!: Array<String>, filter!: ?String, languageDefaultLang!: ?String, languageFieldLangAttribute!: ?String, scoreDefaultScore!: ?Float64, scoreFieldScoreAttribute!: ?String, payloadFieldPayloadAttribute!: ?String, maxtextfields!: Bool, temporarySeconds!: ?Float64, nooffsets!: Bool, nohl!: Bool, nofields!: Bool, nofreqs!: Bool, stopwordsStopwords!: Array<String>, skipinitialscan!: Bool, schema!: Bool, asCmdAlias!: ?String, text!: Bool, tag!: Bool, numeric!: Bool, geo!: Bool, geoshape!: Bool, vector!: Bool, withsuffixtrie!: Bool, indexempty!: Bool, indexmissing!: Bool, sortableUNF!: Bool, noindex!: Bool): Bool
    func ftDropindexifx(index: String, ddDeleteDocs!: Bool): Bool
    func ftList(withclusterstate!: Bool): ArrayList<String>
    func ftConfigGetLegacy(option: String): HashMap<String, String>
    func ftConfigHelpLegacy(option: String): HashMap<String, String>
    func ftConfigSetLegacy(option: String, value: String): Bool
}
