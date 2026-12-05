# 率儿的软糖挑战

一个纯 HTML / CSS / JavaScript 的单页像素迷宫小游戏，主角是裴真率的黄色小鸡动物塑形象。

## 在线预览

https://2414606433l-sketch.github.io/chidouren/

## 本地运行

直接用浏览器打开 `index.html` 即可，无需依赖或构建步骤。

## 排行榜（Supabase）

成绩会通过 Supabase 的 RPC 写入公共排行榜，所有访客都能看到 Top 10，并在结束后提交自己的最高分。

首次部署时，在 Supabase 项目的 **SQL Editor** 中执行一次 [`supabase-schema.sql`](./supabase-schema.sql)，然后刷新游戏页面即可。

前端只使用可公开的 `publishable key`；真正的权限由 RPC 和 RLS 控制。请不要把 `service_role` key 放进前端。

## 文件说明

- `index.html`：包含全部结构、样式与游戏逻辑的单文件网页
- `supabase-schema.sql`：排行榜数据表和 RPC 的一次性初始化脚本
