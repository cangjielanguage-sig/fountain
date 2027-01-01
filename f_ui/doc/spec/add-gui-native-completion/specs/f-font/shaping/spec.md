# Spec Delta: f-font/shaping

## ADDED Requirements

### Requirement: GSUB 特性选择与完整 Bidi 重排
系统 SHALL 解析 GSUB ScriptList/FeatureList/LookupList，按 `liga/rlig/calt/dlig/ccmp` 特性选择启用 lookup，支持 lookupType 1（单替换）与 type 4（连字）按查找顺序应用；Bidi SHALL 按 UAX#9 核心规则处理 L/R/AL/EN/AN/NSM/中性/显式嵌入（LRE/RLE/LRO/RLO/PDF）、隐式级别与按级别重排。

#### Scenario: 特性选择、单替换与复杂方向
- **WHEN** 字体 GSUB 含 fd 特性与单替换、连字；布局含数字/标点/希伯来文及 `RLE..PDF` 文本
- **THEN** 仅启用特性中的 lookup 生效；显式嵌入内文本级别提升并按级别反转，数字与中性字符按规则归属方向
