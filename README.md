# TFHpple 库 · AI 使用手册

> 面向业务方 AI(代码生成/集成)的速查文档。本文档基于本仓库实际源码整理,不依赖外部上游版本。
> 源码出自 [topfunky/hpple](https://github.com/topfunky/hpple)(Geoffrey Grosenbach;`XPathQuery` 出自 Matt Gallagher),MIT 许可。

---

## 1. 库定位:一句话说明

TFHpple 是 iOS/macOS 上一个 **HTML/XML 解析 + XPath 查询** 的 Objective-C 库,基于 `libxml2`。
**适用场景**:从 HTML/XML 文本中按 XPath 提取节点、属性、文本(典型用途:抓取静态页面/解析服务端返回 XML)。
**不适用场景**:执行 JavaScript、模拟浏览器、DOM 修改后回写、超大文档流式处理。

---

## 2. 集成与依赖

Swift Package,只依赖系统自带的 `libxml2`(由包自己链接,工程不用再配头文件路径与 `libxml2.tbd`):

```swift
.package(url: "https://github.com/opensrdmain/TFHpple.git", from: "1.0.1")
```

公开头文件(在 `include/`)两个:`TFHpple.h`、`TFHppleElement.h`。`XPathQuery.h` 是实现细节,包外引用不到。

```objc
#import "TFHpple.h"   // 会自动带入 TFHppleElement.h;也可以写 @import TFHpple;
```

---

## 3. 核心 API 速查

### 3.1 TFHpple(解析入口)

构造(实例 / 工厂方法成对存在,功能完全相同):

| 方法 | 用途 |
| --- | --- |
| `initWithHTMLData:` / `hppleWithHTMLData:` | HTML,默认编码 |
| `initWithHTMLData:encoding:` / `hppleWithHTMLData:encoding:` | HTML,指定编码(如 `@"UTF-8"`、`@"GBK"`) |
| `initWithXMLData:` / `hppleWithXMLData:` | XML,默认编码 |
| `initWithXMLData:encoding:` / `hppleWithXMLData:encoding:` | XML,指定编码 |
| `initWithData:isXML:` / `hppleWithData:isXML:` | 通用,运行时区分 |
| `initWithData:encoding:isXML:` | 通用 + 编码 |

查询:

```objc
- (NSArray<TFHppleElement *> *) searchWithXPathQuery:(NSString *)xPathOrCSS;
- (TFHppleElement *)              peekAtSearchWithXPathQuery:(NSString *)xPathOrCSS; // 第一个,无则 nil
```

只读属性:`data`(原始 `NSData`)、`encoding`(`NSString`)。

> 注意:`searchWithXPathQuery:` 形参名虽叫 `xPathOrCSS`,但内部 **只走 XPath**,不解析 CSS 选择器。传 CSS 选择器不会报错,而是返回空数组。

### 3.2 TFHppleElement(单个节点)

属性:

| 属性 | 含义 |
| --- | --- |
| `tagName` | 标签名,如 `@"a"`、`@"div"`、`@"text"`(文本节点) |
| `content` | 节点内容。对文本节点是该段文字;对元素节点是其内部首段文字(由 libxml 拼装) |
| `raw` | 节点的原始序列化字符串(含标签自身) |
| `attributes` | 属性字典 `{属性名: 属性值}` |
| `children` | 子节点数组(每次访问都会**重新构造**新的 `TFHppleElement`,见 §6) |
| `firstChild` | 第一个子节点 |
| `parent` | 父节点(`unsafe_unretained`,见 §6) |

方法:

```objc
- (BOOL) hasChildren;                                  // 比 children.count 更省(不构造数组)
- (BOOL) isTextNode;                                   // tagName == "text" 且 content 非空
- (NSString *)   objectForKey:(NSString *)key;         // 取单个属性,例如 element[@"href"]
- (NSArray *)    childrenWithTagName:(NSString *)tag;  // 直接子级中 tag 匹配的
- (TFHppleElement *) firstChildWithTagName:(NSString *)tag;
- (NSArray *)    childrenWithClassName:(NSString *)cls;// class 完全等于,不是 contains
- (TFHppleElement *) firstChildWithClassName:(NSString *)cls;
- (TFHppleElement *) firstTextChild;                   // 第一个真正的文本子节点
- (NSString *)   text;                                 // = firstTextChild.content,常用
- (NSArray *)    searchWithXPathQuery:(NSString *)xPath; // 在该节点的 raw 上重新做 XPath
```

下标语法糖:

```objc
element[@"href"]        // 等价于 [element objectForKey:@"href"]
```

---

## 4. 典型用法 Recipe

### 4.1 解析 HTML 取所有链接的 href

```objc
NSData *data = ... ; // HTML NSData
TFHpple *doc = [TFHpple hppleWithHTMLData:data encoding:@"UTF-8"];
NSArray<TFHppleElement *> *anchors = [doc searchWithXPathQuery:@"//a"];
for (TFHppleElement *a in anchors) {
    NSString *href = a[@"href"];
    NSString *text = [a text];
    NSLog(@"%@ -> %@", text, href);
}
```

### 4.2 按 class 取节点

```objc
// XPath 语法:contains 用于 class 可能多值的场景
NSArray *items = [doc searchWithXPathQuery:
    @"//div[contains(concat(' ', normalize-space(@class), ' '), ' item ')]"];
```

> 不要直接用 `[@"class"='item']`,因为 HTML 的 class 常常是空格分隔的多值。`childrenWithClassName:` 也只做**等值比较**,不是 contains。

### 4.3 取单值(更安全的写法)

```objc
TFHppleElement *title = [doc peekAtSearchWithXPathQuery:@"//head/title"];
NSString *titleStr = [title text]; // 可能为 nil,调用方自行判空
```

### 4.4 二次查询(在子树内继续 XPath)

```objc
TFHppleElement *list = [doc peekAtSearchWithXPathQuery:@"//ul[@id='news']"];
NSArray *items = [list searchWithXPathQuery:@".//li"]; // 注意以 . 开头表示相对当前节点
```

### 4.5 解析 XML 接口返回

```objc
TFHpple *xml = [TFHpple hppleWithXMLData:respData encoding:@"UTF-8"];
NSArray *records = [xml searchWithXPathQuery:@"/response/data/item"];
for (TFHppleElement *e in records) {
    NSString *idStr = [[e firstChildWithTagName:@"id"] text];
    NSString *name  = [[e firstChildWithTagName:@"name"] text];
    // ...
}
```

---

## 5. XPath 速查(与 TFHpple 实际能力相符)

| 需求 | XPath |
| --- | --- |
| 任意层级所有 `<a>` | `//a` |
| 根下直接子级 `<body>` | `/html/body` |
| 当前节点内的所有 `<li>`(配合 `TFHppleElement -searchWithXPathQuery:`) | `.//li` |
| 带特定属性 | `//img[@src]` |
| 属性等于 | `//div[@id='main']` |
| class 包含某值(推荐) | `//*[contains(concat(' ', normalize-space(@class), ' '), ' active ')]` |
| 第 n 个(从 1 起) | `(//a)[3]` 或 `//ul/li[3]` |
| 文本包含 | `//p[contains(text(), '关键词')]` |
| 文本节点 | `//div[@id='x']/text()` |
| 父节点 | `..` |
| 多条件 | `//a[@href and starts-with(@href, 'https://')]` |

> 不支持 CSS 选择器(`.cls`、`#id`、`>` 等需翻译成 XPath)。

---

## 6. 坑位 & 注意事项(务必看)

1. **`children` 不是缓存的**:每次访问都会**重新分配**新的 `TFHppleElement` 对象数组。在循环里多次访问会有性能与对象身份问题——请用局部变量缓存一次:
   ```objc
   NSArray *kids = element.children;
   ```
2. **`parent` 是 `unsafe_unretained`**:只有当你保留了**父节点**或经由 `children` 路径访问时才有效。脱离持有链直接访问会野指针。
3. **`searchWithXPathQuery:`(实例)与底层 query 失败一致**:解析或 XPath 失败时返回 `nil`(非空数组),调用方应同时兼容 `nil` 和空数组。
4. **`childrenWithClassName:` 只做等值匹配**:对 `class="a b"` 这种多值场景不会命中 `@"a"`。多 class 场景请走 XPath `contains(...)`。
5. **`content` vs `text`**:
   - `content`:当前节点的 nodeContent(libxml 行为:文本节点是文字本身;元素节点会取首段拼接结果)。
   - `text`:封装好的"第一个文本子节点的文字",更符合直觉,**多数场景用这个**。
6. **`raw` 是节点的完整序列化**:适合再喂回 `TFHpple` 重新解析,但 `TFHppleElement -searchWithXPathQuery:` 已经替你做了这件事。
7. **编码**:HTML 不指定编码时,`libxml` 会按文档内 meta 与启发式判断;返回结果出现乱码 → 显式传 encoding。
8. **线程**:`TFHpple` 实例本身无可变共享状态,但 `libxml2` 全局解析过程并非天然并发友好。**不要**在多线程上对同一 `TFHpple` 同时 `searchWithXPathQuery:`,建议每线程各自构造。
9. **没有 `peekAtSearchWithXPathQuery:` 在 `TFHppleElement` 上的公开接口**:该方法只在 `TFHpple` 上对外暴露。子树内取首个请用 `[[node searchWithXPathQuery:@"..."] firstObject]`。
10. **传 `nil` 或非 NSString 的 XPath 会被早返回 `nil`**,但传空字符串 `@""` 会进入 libxml 失败路径并返回 `nil`,需调用方判断。

---

## 7. 性能建议

- 大文档反复 XPath 时,**先用一次 XPath 定位到容器**,再在容器节点上做相对查询(`.//xxx`),避免每次全文搜索。
- 不要在热点路径里频繁访问 `.children` / `.attributes`,这俩**每次都构造新对象**。
- 文档较大时,优先用 `peekAtSearchWithXPathQuery:` 取首个,而不是 `searchWithXPathQuery:` 再 `firstObject`(前者只在 wrapper 层省了一点,实际 libxml 仍走全量;但代码意图更清晰)。

---

## 8. 常见任务 → 代码片段映射(给 AI 用)

| 业务诉求 | 推荐写法 |
| --- | --- |
| 取页面 title | `[[doc peekAtSearchWithXPathQuery:@"//title"] text]` |
| 取所有图片 url | 遍历 `[doc searchWithXPathQuery:@"//img"]` 取 `el[@"src"]` |
| 取某 id 节点的所有直接子 li | `[[doc peekAtSearchWithXPathQuery:@"//*[@id='x']"] childrenWithTagName:@"li"]` |
| 取表格第 1 列文本 | `[doc searchWithXPathQuery:@"//table//tr/td[1]"]` 然后逐个 `text` |
| 判断有没有某节点 | `[doc peekAtSearchWithXPathQuery:@"..."] != nil` |
| 取多 class 中含 `active` 的 | XPath `contains(concat(' ', normalize-space(@class), ' '), ' active ')` |

---

## 9. 最小可运行示例

```objc
NSString *html =
  @"<html><body>"
   "<ul id='news'>"
   "<li class='item active'><a href='/a'>标题A</a></li>"
   "<li class='item'><a href='/b'>标题B</a></li>"
   "</ul></body></html>";
NSData *data = [html dataUsingEncoding:NSUTF8StringEncoding];

TFHpple *doc = [TFHpple hppleWithHTMLData:data encoding:@"UTF-8"];

// 1) 取所有 li
NSArray *lis = [doc searchWithXPathQuery:@"//ul[@id='news']/li"];

// 2) 取 active 的那条
TFHppleElement *active = [doc peekAtSearchWithXPathQuery:
    @"//li[contains(concat(' ', normalize-space(@class), ' '), ' active ')]"];

// 3) 在 active 内继续查询(相对路径 .//)
TFHppleElement *a = [active peekAtSearchWithXPathQuery:@".//a"];
// peekAt... 仅在 TFHpple 上有,TFHppleElement 上等价写法:
TFHppleElement *aAlt = [[active searchWithXPathQuery:@".//a"] firstObject];

NSString *href = a[@"href"];   // @"/a"
NSString *txt  = [a text];     // @"标题A"
```

---

## 10. 速判清单(AI 在生成代码前自检)

- [ ] HTML 还是 XML?用对应的 `hppleWithHTMLData:` / `hppleWithXMLData:`。
- [ ] 是否需要显式 encoding?抓回来出乱码就加上。
- [ ] XPath 中相对子树查询是否以 `.` 开头?(在 `TFHppleElement` 上调用时常忘)
- [ ] class 是否多值?多值用 `contains(concat(...))`。
- [ ] 是否对返回结果做了 `nil` / `count == 0` 双重判空?
- [ ] 循环里有没有重复访问 `.children` / `.attributes`?缓存它。
- [ ] 是否需要跨线程?如需,**每线程独立**构造 `TFHpple`。

---

## 11. 与原版的出入

1.0.0 的 `.h` / `.m` 与原来那份逐字节相同。之后改过的(都在 `XPathQuery.m`):

- **1.0.1** 解析 HTML 时带上 `HTML_PARSE_RECOVER`。原来脚本里出现的任何「`</` + 字母」都被当成结束标签,容器里夹一段 `document.write('<div>…</div>')`,后面的内容就被切到容器外,`//div[@id='content']//p` 只取到前半截。现在与浏览器一致:脚本的内容原样跳过,到 `</script>` 为止。
- **1.0.1** XML 里用了文件自己声明的实体(`<!ENTITY pub "…">`、正文里 `&pub;`)不再崩溃。原来把实体声明当成普通节点去读它的属性。实体的文字照旧在父节点的 `content` 里。
