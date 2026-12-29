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
package fountain::fdbm.config

import std.collection.HashMap

/**
 * 启动配置的聚合根（设计 §3）。
 *
 * `load()` 只解析、不校验跨项约束：跨项校验要等 `CustomLoader` 收集完自定义算法/ID 生成器之后，
 * 由 [FdbmConfig.validate] 执行（见 §10.1 的启动顺序）。
 */
protected class FdbmSettings {
    protected let port: UInt16
    protected let nodes: Array<DatabaseNodeConfig>
    protected let pool: PoolConfig
    protected let loadBalance: LoadBalanceConfig
    protected let partitions: Array<PartitionRuleConfig>
    protected let partitionStep: Int64
    protected let globalTables: Array<GlobalTableConfig>
    protected let catalog: LogicalCatalog
    protected let logicalDatabases: HashMap<String, Array<String>>
    protected let defaultDatabase: String
    protected let idmaker: IdMakerConfig
    protected let cache: CacheConfig
    protected let driverDir: String
    protected let customDir: String
    protected let bootScript: String
    protected let sessionSweepInterval: Duration
    protected let shutdownTimeout: Duration
    protected let checkDuration: Duration
    protected let unavailableChecked: Int64
    protected let sequenceDatabase: String

    private init(port: UInt16, nodes: Array<DatabaseNodeConfig>, pool: PoolConfig,
        loadBalance: LoadBalanceConfig, partitions: Array<PartitionRuleConfig>, partitionStep: Int64,
        globalTables: Array<GlobalTableConfig>, catalog: LogicalCatalog,
        defaultDatabase: String, idmaker: IdMakerConfig, cache: CacheConfig,
        driverDir: String, customDir: String, bootScript: String, sessionSweepInterval: Duration,
        shutdownTimeout: Duration, checkDuration: Duration, unavailableChecked: Int64,
        sequenceDatabase: String) {
        this.port = port
        this.nodes = nodes
        this.pool = pool
        this.loadBalance = loadBalance
        this.partitions = partitions
        this.partitionStep = partitionStep
        this.globalTables = globalTables
        this.catalog = catalog
        this.logicalDatabases = catalog.toMap()
        this.defaultDatabase = defaultDatabase
        this.idmaker = idmaker
        this.cache = cache
        this.driverDir = driverDir
        this.customDir = customDir
        this.bootScript = bootScript
        this.sessionSweepInterval = sessionSweepInterval
        this.shutdownTimeout = shutdownTimeout
        this.checkDuration = checkDuration
        this.unavailableChecked = unavailableChecked
        this.sequenceDatabase = sequenceDatabase
    }

    /** 读取并解析全部配置；任何单项非法都抛 `FdbmException(CONFIG)`（含配置项名与原始值）。 */
    protected static func load(source!: ConfigSource = EnvConfigSource()): FdbmSettings {
        let nodes = FdbmConfig.getNodes(source: source)
        let partitions = FdbmConfig.getPartitions(source: source)
        let globalTables = FdbmConfig.getGlobalTables(source: source)
        let catalog = LogicalCatalog.of(nodes, partitions, source)
        FdbmSettings(
            FdbmConfig.getPort(source: source),
            nodes,
            FdbmConfig.getPool(source: source),
            FdbmConfig.getLoadBalance(source: source),
            partitions,
            FdbmConfig.getPartitionStep(source: source),
            globalTables,
            catalog,
            catalog.default(),
            FdbmConfig.getIdMaker(source: source),
            FdbmConfig.getCache(source: source),
            FdbmConfig.getDriverDir(source: source),
            FdbmConfig.getCustomDir(source: source),
            FdbmConfig.getBootScript(source: source),
            FdbmConfig.getSessionSweepInterval(source: source),
            FdbmConfig.getShutdownTimeout(source: source),
            FdbmConfig.getCheckDuration(source: source),
            FdbmConfig.getUnavailableChecked(source: source),
            FdbmConfig.getSequenceDatabase(source: source, catalog: catalog)
        )
    }
}
