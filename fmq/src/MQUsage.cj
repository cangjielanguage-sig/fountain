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
package fountain::fmq

import fountain::fmq.config.MQConfig

/** 用法文本拼装。 */
protected class MQUsage {
    /** 顶层用法：只列 server / manager。 */
    protected static exclave func root(): String @ local! {
        """
Usage: fmq <command> [options]

Commands:
  server    启动消息队列服务（阻塞运行）
  manager   执行管理命令（注册主题/订阅组、查看列表）

Run 'fmq server --help' or 'fmq manager --help' for details.
"""
    }

    /** `fmq server --help`：配置项 + 目录说明。 */
    protected static exclave func serverHelp(): String @ local! {
        let out: StringBuilder @ local! = StringBuilder() @ local!
        out.append("""
Usage: fmq server [--help]

启动消息队列服务（阻塞运行），配置项：

""")
        out.append(MQConfig.helpText())
        out.append("""
元数据存放在可执行文件目录下的 metas/；消息段与死信分别写入
mqServer_segmentedLogDir / mqServer_deadMsgDir。
""")
        out.toString()
    }

    /** `fmq manager --help`：七个子命令与 --server。 */
    protected static exclave func managerHelp(): String @ local! {
        """
Usage: fmq manager [--server=host:port] <subcommand> [args...]

子命令：
  registerTopic <topic> <queueNum> [delaying=1m1s]
                                         注册主题并分配队列；可选延迟投递（默认 0s）
  deleteTopic <topic>                    删除主题及其消息、订阅组、游标
  registerSubscriber <topic> <group>     注册订阅组
  deleteSubscribeGroup <topic> <group>   删除订阅组
  listTopics                             列出全部主题、队列分配与延迟
  listSubscribeGroups <topic>            列出主题下的订阅组
  stats [topic]                          查询节点级积压/延迟/投递/重投/死信指标

选项：
  --server=host:port   目标服务地址，可出现在子命令前后；
                       缺省读取 mqServer_port 并连接 127.0.0.1:<port>
  --help, -h           打印本帮助
"""
    }
}
