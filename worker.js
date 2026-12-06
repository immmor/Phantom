// ✅ ES模块格式 + 彻底修复prepare undefined + 完整CORS + kkk/pwd登录必过 + 全接口可用
// 多语言消息辅助函数
const LK = ['cn','en','jp','kr','es','vi','ar','ru'];
const t = (d) => JSON.stringify(Object.fromEntries(LK.map(k => [k, d[k] ?? ''])));
const NP = { cn:'[系统通知]', en:'[System Notification]', jp:'[システム通知]', kr:'[시스템 알림]', es:'[Notificación del Sistema]', vi:'[Thông báo Hệ thống]', ar:'[إشعار النظام]', ru:'[Системное уведомление]' };
const nt = (d) => t(Object.fromEntries(LK.map(k => [k, `${NP[k]} ${d[k] ?? ''}`])));

// 给管理员(immmor)推送外部通知：POST 表单（title/body/group/ttl）。不依赖 ctx，调用处直接 await
const notifyAdmin = async (title, body) => {
  const url = 'https://notify.funbua.uk/W6qUt6AoVEN6nQYVnNnuQq';
  const form = new URLSearchParams();
  form.set('title', title);
  form.set('body', body);
  form.set('group', 'Phantom');
  form.set('ttl', '600');
  try {
    await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: form.toString(),
    });
  } catch (e) {}
};

// Supabase 实时消息桥接：把「客服→用户」的回复镜像进 Supabase，前端用 Realtime 接收（无配置则跳过）
async function supabaseInsert(env, table, row) {
  const url = env.SUPABASE_URL, key = env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) return;
  try {
    await fetch(`${url}/rest/v1/${table}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'apikey': key, 'Authorization': `Bearer ${key}`, 'Prefer': 'return=minimal' },
      body: JSON.stringify(row),
    });
  } catch (_) {}
}

function fbChoiceLabel(_match, choice) {
  const map = { a: '主胜', draw: '平局', b: '客胜' };
  return map[choice] || choice;
}

// 邀请返现：被邀请人每开通一笔 VIP 订单（月或年），按订单序号阶梯返现给邀请人
// 阶梯比例：第1笔订单 20%，第2笔订单 15%，第3笔及以后每笔订单 10%（均生成待审核返现记录）
async function grantRebate(DB, inviteeUsername, orderPrice, isYearly, orderId) {
  try {
    const me = await DB.prepare('SELECT invited_by FROM user WHERE username = ?').bind(inviteeUsername).first();
    if (!me?.invited_by) return;
    const inviter = await DB.prepare('SELECT username, rebates FROM user WHERE username = ?').bind(me.invited_by).first();
    if (!inviter) return;
    let rebates = [];
    try { rebates = JSON.parse(inviter.rebates || '[]'); } catch (e) {}
    // 幂等：同一笔订单（orderId）不重复生成返现记录
    if (orderId && rebates.some(r => r.order_id === orderId && r.status !== 'rejected')) return;
    // 统计该被邀请人已产生（未驳回）的返现笔数，决定本次阶梯比例
    const paidCount = rebates.filter(r => r.invitee === inviteeUsername && r.status !== 'rejected').length;
    const rate = paidCount === 0 ? 0.2 : (paidCount === 1 ? 0.15 : 0.1);
    const nowTime = new Date().toISOString().slice(0, 19).replace('T', ' ');
    rebates.unshift({
      invitee: inviteeUsername,
      order_id: orderId || null,
      order_index: paidCount + 1,
      order_type: isYearly ? 'year' : 'month',
      order_price: orderPrice,
      rate: rate,
      rebate: +(orderPrice * rate).toFixed(2),
      status: 'pending',
      created_at: nowTime
    });
    await DB.prepare('UPDATE user SET rebates = ? WHERE username = ?').bind(JSON.stringify(rebates), inviter.username).run();
  } catch (e) {}
}

// ========== Upstash Redis REST 客户端（无依赖，Worker 兼容） ==========
// 在 Cloudflare Worker 控制台 Settings → Variables/Secrets 中配置：
//   UPSTASH_REDIS_REST_URL   例如 https://xxx.upstash.io
//   UPSTASH_REDIS_REST_TOKEN 例如 Axxxxxxxx
// 用法：redis(env,'SET','key','val','EX',60) / redis(env,'GET','key') / redis(env,'DEL','key')
async function redis(env, ...args) {
  const base = (env.UPSTASH_REDIS_REST_URL || '').replace(/\/+$/, '');
  const token = env.UPSTASH_REDIS_REST_TOKEN || '';
  const url = base + '/' + args.map(a => encodeURIComponent(String(a))).join('/');
  const res = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
  if (!res.ok) throw new Error('Upstash HTTP ' + res.status);
  const data = await res.json();
  if (data.error) throw new Error('Upstash: ' + data.error);
  return data.result; // 不存在的 key 返回 null
}

// ===== Redis 布隆过滤器（登录/注册「是否已注册」快速预检，减少 DB 查询）=====
// 位数组持久化在 Upstash Redis 的 bitmap（bf_user）里；只保证「肯定不存在」可信，
// 「可能存在」必须回 DB 确认。标准布隆不支持删除；误判只会假阳性，不会假阴性。
const BF_M = 1 << 20;            // 位数组 ~104万 bit ≈ 128KB；配合 BF_K=7 误判率约 1%
const BF_K = 7;                  // 哈希函数个数（按目标误判率 p≈1% 取 -ln(p)/ln2）
const bfHash = (x, seed) => {
  let h = (0x811c9dc5 ^ seed) >>> 0;
  for (let i = 0; i < x.length; i++) { h ^= x.charCodeAt(i); h = Math.imul(h, 0x01000193); }
  return h >>> 0;
};
const bfPositions = (key) => {
  const h1 = bfHash(key, 0), h2 = bfHash(key, 0x9e3779b9);
  const out = [];
  for (let i = 0; i < BF_K; i++) out.push(((h1 + i * h2) >>> 0) % BF_M);
  return out;
};
// 写：一次 BITFIELD SET 把 k 个位置置 1
const BFAdd = async (env, name, key) => {
  const ps = bfPositions(key);
  const args = ['BITFIELD', name];
  for (const p of ps) args.push('SET', 'u1', p, 1);
  try { await redis(env, ...args); } catch (e) {}
};
// 读：一次 BITFIELD GET 取 k 位；全 1=可能存在，有 0=肯定不存在。Redis 异常时保守返回 true（回 DB）
const BFMaybe = async (env, name, key) => {
  const ps = bfPositions(key);
  const args = ['BITFIELD', name];
  for (const p of ps) args.push('GET', 'u1', p);
  try {
    const res = await redis(env, ...args);
    const arr = Array.isArray(res) ? res : (res && res.result);
    return Array.isArray(arr) ? arr.every(v => v === 1) : true;
  } catch (e) {
    return true;
  }
};
// 仅在回填完成后启用「肯定不存在即拒绝」优化（避免上线初期误拒老用户）
const bfEnabled = async (env) => {
  try { return (await redis(env, 'GET', 'bf_user_init')) === '1'; } catch (e) { return false; }
};

// ===== Redis 滑动窗口限流（防爆破 / 刷接口）=====
// 维度 key 自定义（如按 IP、用户名、邮箱）；windowSec 秒内请求数 > limit 即拒绝。
// 用 ZSET 记录每次请求时间戳，滑动剔除窗口外记录；Redis 异常时 fail-open 放行，不阻断业务。
const rateLimit = async (env, key, limit, windowSec) => {
  const rk = 'ratelimit:' + key;
  const now = Date.now();
  const min = now - windowSec * 1000;
  try {
    await redis(env, 'ZREMRANGEBYSCORE', rk, '-inf', min);   // 剔除窗口外旧记录
    const count = await redis(env, 'ZCARD', rk);             // 当前窗口内计数
    if (count >= limit) {
      const oldest = await redis(env, 'ZRANGE', rk, 0, 0, 'WITHSCORES');
      let retryAfter = windowSec;
      if (Array.isArray(oldest) && oldest[1] != null) {
        retryAfter = Math.max(1, Math.ceil((Number(oldest[1]) + windowSec * 1000 - now) / 1000));
      }
      return { allowed: false, retryAfter, limit, remaining: 0 };
    }
    await redis(env, 'ZADD', rk, now, now + ':' + Math.random().toString(36).slice(2, 8));
    await redis(env, 'EXPIRE', rk, windowSec + 1);
    return { allowed: true, retryAfter: 0, limit, remaining: limit - count - 1 };
  } catch (e) {
    return { allowed: true, retryAfter: 0, limit, remaining: -1 };
  }
};

// ========== 可插拔 AI 对话（默认 Agnes AI，非流式） ==========
// 接入新模型：在 AI_PROVIDERS 中新增一项即可，无需改动 callAI 与路由。
// 每个 provider 需提供：
//   endpoint     请求地址
//   apiKeyEnv    存放 API Key 的 Worker 环境变量名（在控制台 Secrets 中配置）
//   defaultModel 默认模型名
//   buildBody    根据入参构造请求体（messages / model / 可选 temperature / maxTokens）
//   parseReply   从响应 JSON 中解析出回复文本
const AI_PROVIDERS = {
  agnes: {
    endpoint: 'https://api.agnes-ai.cn/v1/chat/completions',
    apiKeyEnv: 'AGNES_API_KEY',
    defaultModel: 'agnes-2.5-flash',
    buildBody: ({ model, messages, temperature, maxTokens }) => ({
      model: model || 'agnes-2.5-flash',
      messages,
      temperature: temperature ?? 0.7,
      max_tokens: maxTokens || 1024,
    }),
    parseReply: (data) => data?.choices?.[0]?.message?.content ?? '',
  },
  // 示例：接入 OpenAI（去掉注释并在控制台配置 OPENAI_API_KEY 即可）
  // openai: {
  //   endpoint: 'https://api.openai.com/v1/chat/completions',
  //   apiKeyEnv: 'OPENAI_API_KEY',
  //   defaultModel: 'gpt-4o-mini',
  //   buildBody: ({ model, messages, temperature, maxTokens }) => ({
  //     model: model || 'gpt-4o-mini',
  //     messages,
  //     temperature: temperature ?? 0.7,
  //     max_tokens: maxTokens || 1024,
  //   }),
  //   parseReply: (data) => data?.choices?.[0]?.message?.content ?? '',
  // },
  // Gemini：模型名在 URL 中，key 走 query 参数，消息体为 contents 结构
  // 控制台需配置 GEMINI_API_KEY；role 映射 user->user / assistant->model / system->systemInstruction
  gemini: {
    endpoint: (model) => `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
    auth: 'query',
    apiKeyEnv: 'GEMINI_API_KEY',
    defaultModel: 'gemini-flash-latest',
    buildBody: ({ messages, temperature, maxTokens }) => {
      const sys = messages.filter(m => m.role === 'system').map(m => m.content).join('\n');
      const contents = messages
        .filter(m => m.role !== 'system')
        .map(m => ({
          role: m.role === 'assistant' ? 'model' : 'user',
          parts: [{ text: m.content }],
        }));
      const body = { contents };
      if (sys) body.systemInstruction = { parts: [{ text: sys }] };
      const gen = {};
      if (temperature != null) gen.temperature = temperature;
      if (maxTokens) gen.maxOutputTokens = maxTokens;
      if (Object.keys(gen).length) body.generationConfig = gen;
      return body;
    },
    parseReply: (data) => {
      const parts = data?.candidates?.[0]?.content?.parts;
      if (!Array.isArray(parts)) return '';
      return parts.map(p => p.text || '').join('');
    },
  },
};

// 通用 AI 调用（非流式，返回 { reply, model, raw }）
async function callAI(env, { provider = 'agnes', model, messages, temperature, maxTokens } = {}) {
  const p = AI_PROVIDERS[provider];
  if (!p) throw new Error('未知的 AI provider: ' + provider);
  const apiKey = env[p.apiKeyEnv];
  if (!apiKey) throw new Error(`未配置 API Key 环境变量: ${p.apiKeyEnv}`);
  const finalModel = model || p.defaultModel;

  // endpoint 可为字符串，或 (model) => url 的函数（如 Gemini 把模型名放进 URL）
  const endpoint = typeof p.endpoint === 'function' ? p.endpoint(finalModel) : p.endpoint;

  // 鉴权方式：'bearer'（默认，放 Authorization 头）或 'query'（key 放 query 参数，如 Gemini）
  const authMode = p.auth || 'bearer';
  const headers = { 'Content-Type': 'application/json', ...(p.headers || {}) };
  let finalEndpoint = endpoint;
  if (authMode === 'bearer') {
    headers['Authorization'] = `Bearer ${apiKey}`;
  } else if (authMode === 'query') {
    finalEndpoint += (endpoint.includes('?') ? '&' : '?') + 'key=' + encodeURIComponent(apiKey);
  }

  const res = await fetch(finalEndpoint, {
    method: 'POST',
    headers,
    body: JSON.stringify(p.buildBody({ model: finalModel, messages, temperature, maxTokens })),
  });
  if (!res.ok) {
    const text = await res.text();
    throw new Error(`AI 接口 HTTP ${res.status}: ${text.slice(0, 500)}`);
  }
  const data = await res.json();
  const reply = p.parseReply(data);
  if (!reply) throw new Error('AI 接口返回空回复');
  return { reply, model: finalModel, raw: data };
}

// 自动续费单个用户的函数
async function autoRenewUser(DB, user) {
  const now = new Date();
  const expireDate = user.v_expire_date ? new Date(user.v_expire_date.replace(' ', 'T') + 'Z') : null;
  const isVipValid = expireDate && expireDate > now;
  
  // 计算还有多久过期（毫秒）
  const timeUntilExpire = expireDate ? expireDate.getTime() - now.getTime() : Infinity;
  const oneDayInMs = 24 * 60 * 60 * 1000;

  // 如果未开启自动续费，直接返回
  if (!user.auto_rewn) return null;
  
  // 如果已经过期，或者距离过期还有不到 1 天，才执行续费
  const shouldRenew = !isVipValid || timeUntilExpire <= oneDayInMs;
  
  if (!shouldRenew) return null;

  const pp = user.price_plan ? JSON.parse(user.price_plan) : {};
  const mp = pp.monthly_discount || 10, ap = pp.annual_discount || 100;
  let dur, pr;
  
  if (user.balance >= ap) { dur = 365; pr = ap; }
  else if (user.balance >= mp) { dur = 30; pr = mp; }
  else return null;

  // 自动续费专属福利：每次续费额外赠送 2 天
  const actualDays = dur + 2;

  const lc = await DB.prepare('SELECT key, value FROM link WHERE key IN (?,?,?,?)').bind('clash_monthly','v2ray_monthly','clash_yearly','v2ray_yearly').all();
  const cfg = {}; lc.results.forEach(r => cfg[r.key] = r.value);
  const ne = new Date(); ne.setDate(ne.getDate() + actualDays);
  const yr = dur === 365;
  const cl = user.v_link_clash || (yr ? cfg.clash_yearly : cfg.clash_monthly);
  const v2 = user.v_link_v2ray || (yr ? cfg.v2ray_yearly : cfg.v2ray_monthly);

  // 读取已有下单记录，补一条自动续费订单（与 open-vip 保持一致）
  let vorders = [];
  try {
    const voRow = await DB.prepare('SELECT vorders FROM user WHERE username = ?').bind(user.username).first();
    vorders = JSON.parse(voRow?.vorders || '[]');
  } catch (e) {
    vorders = [];
  }
  const renewOrderId = Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
  vorders.unshift({
    id: renewOrderId,
    type: 'vip',
    duration: actualDays,
    price: pr,
    created_at: new Date().toISOString().slice(0, 19).replace('T', ' '),
    method: 'balance',
    status: 'success',
    auto: true,
    balance_before: user.balance, // 续费前余额：函数入参 user 已从 DB 读出
    balance_after: null // 续费后余额：UPDATE 后从 DB 回读再补全
  });
  if (vorders.length > 50) vorders = vorders.slice(0, 50);
  const vordersStr = JSON.stringify(vorders);

  // 自动续费只延长有效期与链接，不重新生成 v_token（沿用用户原有 token，避免旧 token 失效）
  // 防重复续费：仅当库中 v_expire_date 仍处于「待续费」区间时才扣费，
  // 避免定时任务与 /api/vip-status 并发/重试导致同一用户被扣两次费、发两条消息
  const guardDue = new Date(now.getTime() + oneDayInMs).toISOString().slice(0, 19).replace('T', ' ');
  const r = await DB.prepare('UPDATE user SET balance = balance - ?, v_expire_date = ?, v_link_clash = ?, v_link_v2ray = ?, vorders = ? WHERE username = ? AND (v_expire_date IS NULL OR v_expire_date <= ?)').bind(pr, ne.toISOString().slice(0,19).replace('T',' '), cl, v2, vordersStr, user.username, guardDue).run();
  
  if (r.success && r.meta.changes > 0) {
    const nowStr = new Date().toISOString().slice(0,19).replace('T',' ');

    // 续费后余额：从 DB 回读的真实值（非计算值），补全订单并写回 vorders
    const afterBal = await DB.prepare('SELECT balance FROM user WHERE username = ?').bind(user.username).first();
    vorders[0].balance_after = afterBal ? afterBal.balance : null;
    await DB.prepare('UPDATE user SET vorders = ? WHERE username = ?').bind(JSON.stringify(vorders), user.username).run();

    // 邀请返现：自动续费是一笔 VIP 订单，按阶梯比例给邀请人生成待审核返现记录（orderId 保证幂等）
    await grantRebate(DB, user.username, pr, yr, renewOrderId);

    // 给用户发送通知（多语言）
    await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)').bind(user.username, nt({
      cn: `您的VIP已自动续费成功！金额：${pr}元，天数：${actualDays}天（含自动续费赠送2天）`,
      en: `Your VIP has been automatically renewed successfully! Amount: ¥${pr}, Days: ${actualDays} (incl. 2 bonus days)`,
      jp: `VIPの自動更新が成功しました！金額：${pr}円、日数：${actualDays}日（自動更新ボーナス2日含む）`,
      kr: `VIP 자동 갱신 성공! 금액: ¥${pr}, 일수: ${actualDays}일 (자동 갱신 보너스 2일 포함)`,
      es: `¡Renovación automática de VIP exitosa! Monto: ¥${pr}, Días: ${actualDays} (incl. 2 días de regalo)`,
      vi: `Gia hạn VIP tự động thành công! Số tiền: ¥${pr}, Ngày: ${actualDays} (gồm 2 ngày tặng thêm)`,
      ar: `تم تجديد VIP تلقائيًا بنجاح! المبلغ: ¥${pr}, الأيام: ${actualDays} (يشمل يومين هدية)`,
      ru: `Автоматическое продление VIP успешно! Сумма: ¥${pr}, Дни: ${actualDays} (включая 2 бонусных дня)`
    }), nowStr).run();
    
    // 给管理员发送通知（仅中文）
    await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)').bind('immmor', `用户 ${user.username} 自动续费VIP成功！金额：${pr}元，天数：${actualDays}天（含自动续费赠送2天）`, nowStr).run();
    await notifyAdmin('VIP自动续费', `用户 ${user.username} 自动续费VIP成功！金额：${pr}元，天数：${actualDays}天（含自动续费赠送2天）`);
    
    return { username: user.username, amount: pr, days: actualDays };
  }
  
  return null;
}

// ========== 用户卡号（站点装饰卡用，唯一 + 持久化） ==========
const CARD_PREFIX = '5266'; // 卡号前缀（4 位），想换风格改这里

// 生成 16 位卡号：前缀 + 12 位随机数字
function generateCardNumber() {
  const bytes = new Uint8Array(12);
  crypto.getRandomValues(bytes);
  let digits = '';
  for (let i = 0; i < 12; i++) digits += bytes[i] % 10;
  return CARD_PREFIX + digits;
}


// 登录信息混淆：userInfo + pricePlan + exp 打包成 JSON，XOR 后 base64（仅混淆、可逆、无签名）
const LOGIN_OBF_KEY = 'PHANTOM_LOGIN_OBF_KEY_2024';
function obfuscateLogin(str) {
  const key = new TextEncoder().encode(LOGIN_OBF_KEY);
  const bytes = new TextEncoder().encode(str);
  const out = new Uint8Array(bytes.length);
  for (let i = 0; i < bytes.length; i++) out[i] = bytes[i] ^ key[i % key.length];
  let bin = '';
  for (let i = 0; i < out.length; i++) bin += String.fromCharCode(out[i]);
  return btoa(bin);
}
function deobfuscateLogin(b64) {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  const key = new TextEncoder().encode(LOGIN_OBF_KEY);
  const out = new Uint8Array(bytes.length);
  for (let i = 0; i < bytes.length; i++) out[i] = bytes[i] ^ key[i % key.length];
  return new TextDecoder().decode(out);
}
function getLoginExp(authToken) {
  try {
    const obj = JSON.parse(deobfuscateLogin(authToken));
    return Number(obj.e) || 0;
  } catch (e) {
    // 兼容旧格式 token（<uuid>.<expMs>），部署过渡期已登录用户不会被迫下线
    try { return Number(authToken.split('.')[1]) || 0; } catch (e2) { return 0; }
  }
}

const FORCE_CHANGE_EMAIL_USERS = new Set([
  'collinslee123'
]);

// 生成新鉴权 token 并持久化：把 userInfo + pricePlan + 过期时间(exp, ms) 一并打包混淆进 p_token 本身
// 登录响应只返回 p_token，前端解码即可还原全部信息（不再单独返回明文 userInfo / pricePlan）
async function newPToken(DB, username, userInfoObj, pricePlan) {
  // 订单历史(vorders)体积大且可经 /api/get-user 重新拉取，不打包进 token，避免 p_token 过长
  const { vorders, ...userInfoSlim } = userInfoObj;
  // 强制改邮箱标记：登录账号在名单内则要求先改邮箱（修改成功后 username 变化即不再命中）
  userInfoSlim.mustChangeEmail = FORCE_CHANGE_EMAIL_USERS.has(userInfoObj.username);
  // 设备上限随登录态下发；旧库缺字段时兜底 3
  let maxDevices = 3;
  try {
    const row = await DB.prepare('SELECT max_devices FROM user WHERE username = ?').bind(username).first();
    if (row?.max_devices != null) maxDevices = Number(row.max_devices) || 3;
  } catch (e) {}
  userInfoSlim.max_devices = maxDevices;
  const payload = JSON.stringify({
    u: userInfoSlim,
    p: pricePlan,
    e: Date.now() + 24 * 60 * 60 * 1000  // 过期时间戳(ms)，随 JSON 一起打包进 token
  });
  const token = obfuscateLogin(payload);
  try { await DB.prepare('UPDATE user SET p_token = ? WHERE username = ?').bind(token, username).run(); } catch (e) {}
  return token;
}

// 取用户卡号，没有就补发一张（唯一索引防撞号，撞了就重试）
async function ensureCardNumber(DB, rowid) {
  if (!rowid) return '';
  let row = null;
  try {
    row = await DB.prepare('SELECT card_number FROM user WHERE rowid = ?').bind(rowid).first();
  } catch (e) {
    return '';
  }
  if (!row) return '';
  if (row.card_number) return row.card_number;
  for (let i = 0; i < 8; i++) {
    const card = generateCardNumber();
    try {
      await DB.prepare('UPDATE user SET card_number = ? WHERE rowid = ?').bind(card, rowid).run();
      return card;
    } catch (e) {
      // 撞号 → 换一个再来
    }
  }
  return '';
}

// 注册时挑一个尚未被占用的卡号
async function pickUniqueCardNumber(DB) {
  for (let i = 0; i < 8; i++) {
    const card = generateCardNumber();
    try {
      const exists = await DB.prepare('SELECT 1 AS ok FROM user WHERE card_number = ?').bind(card).first();
      if (!exists) return card;
    } catch (e) {
      return card;
    }
  }
  return generateCardNumber();
}

// ===== talangya 代理：401 自动重新登录换 cookie 再试一次 =====
// ponytail: 登录 POST 直接给 set-cookie（不像 smsactive 还要再 GET panel）
let talCookie = '';
const TAL_UA = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/151.0.0.0 Safari/537.36';
const DEFAULT_TAL_COOKIE = 'ACG-SHOP=l9hhhl05jctiudp28lqm8ae4is; USER_SESSION=ZXlKMGVYQWlPaUpLVjFRaUxDSjFhV1FpT2pNNU16QXdMQ0poYkdjaU9pSklVekkxTmlKOS5leUpsZUhCcGNtVWlPakU0TWpNek1EVTJNelFzSW14dloybHVWR2x0WlNJNklqSXdNall0TVRBdE1USWdNRGs2TkRjNk1UUWlmUS5xMjAzbHN2VTZ1Q0JFVnpQbWJUYjAxX0ZZMUYweFVXQnJyRDZ6ZllOU1d3';

async function talCookieRefresh(env) {
  const r = await fetch('https://talangya.com/user/api/authentication/login', {
    method: 'POST', signal: AbortSignal.timeout(10000),
    headers: {
      'accept': 'application/json, text/javascript, */*; q=0.01',
      'content-type': 'application/x-www-form-urlencoded; charset=UTF-8',
      'origin': 'https://talangya.com', 'referer': 'https://talangya.com/',
      'user-agent': TAL_UA, 'x-requested-with': 'XMLHttpRequest',
      'cookie': 'ACG-SHOP=d4tuugthg3i49cj66fqnfo48p4'
    },
    body: new URLSearchParams({
      username: env.TALANGYA_USERNAME || 'immmor@foxmail.com',
      password: env.TALANGYA_PASSWORD || 'Wang123.',
      remember: '1'
    }).toString()
  });
  const sc = r.headers.get('set-cookie') || '';
  const cookies = (sc.match(/(?:ACG-SHOP|USER_SESSION)=[^;,\s]+/g) || []).join('; ');
  if (!cookies) throw new Error('talangya 重新登录未拿到有效 cookie');
  talCookie = cookies + ';';
  return talCookie;
}

async function talangyaFetch(env, apiPath, opts = {}) {
  const call = () => fetch('https://talangya.com' + apiPath, {
    method: opts.method || 'GET', body: opts.body, signal: AbortSignal.timeout(10000),
    headers: {
      'accept': opts.accept || '*/*', 'accept-language': 'zh-CN,zh;q=0.9',
      'referer': 'https://talangya.com/', 'user-agent': TAL_UA, 'x-requested-with': 'XMLHttpRequest',
      'cookie': talCookie || env.TALANGYA_COOKIE || DEFAULT_TAL_COOKIE,
      ...(opts.body ? { 'content-type': 'application/x-www-form-urlencoded; charset=UTF-8', 'origin': 'https://talangya.com' } : {})
    }
  });
  let r = await call();
  if (r.status === 401) {
    try {
      await talCookieRefresh(env);
      r = await call();
    } catch (e) {
      console.error('talangya 重新登录失败:', e);
    }
  } else {
    // 上游 cookie 失效时返回的是 HTTP 200 + code:0 的业务错误（如「您未登录，请先登录」），
    // 不是 401，需要识别后重新登录再试一次
    try {
      const t = await r.clone().text();
      let j = null;
      try { j = JSON.parse(t); } catch {}
      if (j && (j.code === 0 || j.code === 401 || j.code === 403) &&
          /未登录|请先登录|登录已过期|登录超时|重新登录/.test(String(j.msg || ''))) {
        console.error('talangya 业务级未登录，刷新 cookie 重试:', j.msg);
        await talCookieRefresh(env);
        r = await call();
      }
    } catch (e) {
      console.error('talangya 未登录重试失败:', e);
    }
  }
  return r;
}

// ===== smsactivate 代理：cookie 共一份，上游 401 就重新登录换 cookie 再试一次 =====
// ponytail: 单 isolate 共享即可（只有一个 smsactive 账号）；多账号再改成 per-env Map
let smsCookie = '';
const SMS_UA = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36';
const DEFAULT_SMS_COOKIE = '_ym_isad=2; cy_remember_token=24d2a573dc4a662c296966992bad4175ae746ec752ceb1fc396b7563d9c4da00; cy_soft_session=c8oqfis099digk97tl0ik02q08b63uu5';

async function smsCookieRefresh(env) {
  const h = {
    'accept': '*/*', 'content-type': 'application/x-www-form-urlencoded; charset=UTF-8',
    'origin': 'https://smsactive.org', 'referer': 'https://smsactive.org/index.php/',
    'user-agent': SMS_UA, 'x-requested-with': 'XMLHttpRequest',
    'cookie': 'cy_soft_session=jj6qg4qbdengu1v4jnnr48ga95nhhv2m;'
  };
  await fetch('https://smsactive.org/login', {
    method: 'POST', headers: h, signal: AbortSignal.timeout(10000),
    body: new URLSearchParams({
      emailInput: env.SMSACTIVATE_EMAIL || 'ninenine000099@gmail.com',
      passwordInput: env.SMSACTIVATE_PASSWORD || 'Wang123.'
    }).toString()
  });
  // login.js: POST 不下发 cookie，登录后 GET panel 才拿到续期的 set-cookie
  const r = await fetch('https://smsactive.org/index.php/panel', { headers: h, signal: AbortSignal.timeout(10000) });
  const sc = r.headers.get('set-cookie') || '';
  const cy = (sc.match(/cy_[a-z_]+=[^;,\s]+/g) || []).join('; ');
  if (!cy) throw new Error('重新登录未拿到有效 cookie');
  smsCookie = cy + ';';
  return smsCookie;
}

async function smsFetch(env, apiPath) {
  const call = () => fetch('https://smsactive.org' + apiPath, {
    signal: AbortSignal.timeout(10000),
    headers: {
      'accept': '*/*', 'accept-language': 'zh-CN,zh;q=0.9', 'priority': 'u=1, i',
      'referer': 'https://smsactive.org/panel',
      'sec-ch-ua': '"Not:A-Brand";v="8", "Chromium";v="156", "Google Chrome";v="156"',
      'sec-ch-ua-mobile': '?0', 'sec-ch-ua-platform': '"macOS"',
      'sec-fetch-dest': 'empty', 'sec-fetch-mode': 'cors', 'sec-fetch-site': 'same-origin',
      'user-agent': SMS_UA,
      'cookie': smsCookie || env.SMSACTIVATE_COOKIE || DEFAULT_SMS_COOKIE
    }
  });
  let r = await call();
  if (r.status === 401) {
    try {
      await smsCookieRefresh(env);
      r = await call();
    } catch (e) {
      console.error('smsactivate 重新登录失败:', e);
    }
  }
  return r;
}

// ===== 反爬签名校验（与 index.html 内前端算法保持一致） =====
const rotl = (x, n) => ((x << n) | (x >>> (32 - n))) >>> 0;
function mix(str, seed) {
  let a = (seed ^ 0x9e3779b9) >>> 0;
  let b = (seed ^ 0x85ebca6b) >>> 0;
  let c = (seed ^ 0xc2b2ae35) >>> 0;
  let d = (seed ^ 0x27d4eb2f) >>> 0;
  for (let i = 0; i < str.length; i++) {
    const ch = str.charCodeAt(i);
    a = (rotl((a ^ ch) >>> 0, 7) + Math.imul(a, 0x01000193)) >>> 0;
    b = (rotl((b ^ a) >>> 0, 11) + Math.imul(b, 0x85ebca77)) >>> 0;
    c = (rotl((c ^ b) >>> 0, 13) + Math.imul(c, 0xc2b2ae3d)) >>> 0;
    d = (rotl((d ^ c) >>> 0, 17) + Math.imul(d, 0x27d4eb2f)) >>> 0;
  }
  return [a, b, c, d];
}
function diffuse(state, times) {
  let [a, b, c, d] = state;
  for (let r = 0; r < times; r++) {
    a = rotl((a ^ b) >>> 0, 5) >>> 0;
    b = rotl((b + c) >>> 0, 9) >>> 0;
    c = rotl((c ^ d) >>> 0, 13) >>> 0;
    d = rotl((d + a) >>> 0, 17) >>> 0;
    a = (a ^ Math.imul(b, 0x9e3779b1)) >>> 0;
    b = (b ^ Math.imul(c, 0x85ebca77)) >>> 0;
    c = (c ^ Math.imul(d, 0xc2b2ae3d)) >>> 0;
    d = (d ^ Math.imul(a, 0x27d4eb2f)) >>> 0;
  }
  return [a, b, c, d];
}
const toHex = (state) => state.map((n) => n.toString(16).padStart(8, '0')).join('');
function verifySign(method, target, bodyStr, ts, nc, fp) {
  const raw = [method.toUpperCase(), target, bodyStr, String(ts), nc, fp].join('\u0001');
  let state = diffuse(mix(raw, (ts ^ 0x5a5a5a5a) >>> 0), 12);
  const fpState = mix(fp, 0x1234567);
  state = diffuse([
    state[0] ^ fpState[1], state[1] ^ fpState[3],
    state[2] ^ fpState[0], state[3] ^ fpState[2]
  ], 8);
  return toHex(state);
}

// ========== App 更新配置：版本号与更新日志由开发者手动维护 ==========
// 下载链接固定指向 R2 的 latest/ 目录（文件名已去掉版本号，由 CI 生成别名）
// 优先匹配 platform-arch，找不到时回退到 platform
// iOS 暂无安装包，不放进下载表
const R2_DOWNLOAD_BASE = 'https://download.funbua.uk/latest';
const APP_UPDATE = {
  version: '1.2.3',
  // 强制更新：设置版本号后，本地版本与之不一致时必须更新，弹窗不可关闭；留空表示不强制
  // 例：forceUpdateVersion: '1.2.2' 表示低于/不等于 1.2.2 的用户必须更新
  forceUpdateVersion: '1.2.3',
  downloads: {
    // Android
    'android-arm64': `${R2_DOWNLOAD_BASE}/Phantom-android-arm64.apk`,
    'android-armv7': `${R2_DOWNLOAD_BASE}/Phantom-android-armv7.apk`,
    'android-x64': `${R2_DOWNLOAD_BASE}/Phantom-android-x64.apk`,
    android: `${R2_DOWNLOAD_BASE}/Phantom-android-arm64.apk`,
    // macOS
    'macos-arm64': `${R2_DOWNLOAD_BASE}/Phantom-macos-arm64.dmg`,
    'macos-x64': `${R2_DOWNLOAD_BASE}/Phantom-macos-x64.dmg`,
    macos: `${R2_DOWNLOAD_BASE}/Phantom-macos-arm64.dmg`,
    // Windows
    'windows-x64': `${R2_DOWNLOAD_BASE}/Phantom-windows-x64.exe`,
    'windows-arm64': `${R2_DOWNLOAD_BASE}/Phantom-windows-arm64.exe`,
    windows: `${R2_DOWNLOAD_BASE}/Phantom-windows-x64.exe`,
    // Linux
    'linux-x64': `${R2_DOWNLOAD_BASE}/Phantom-linux-x64.deb`,
    'linux-arm64': `${R2_DOWNLOAD_BASE}/Phantom-linux-arm64.deb`,
    linux: `${R2_DOWNLOAD_BASE}/Phantom-linux-x64.deb`
  },
  changelog: [
    '视觉与交互体验优化',
    '修复已知问题'
  ]
};

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const path = url.pathname;

    // ========== 1. 全局CORS跨域处理（前端无报错） ==========
    if (request.method === 'OPTIONS') {
      return new Response(null, {
        headers: {
          'Access-Control-Allow-Origin': '*',
          'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
          'Access-Control-Allow-Headers': 'Content-Type, Authorization, x-mj-cookie, cookie, X-Phantom-Ts, X-Phantom-Nonce, X-Phantom-Sign, X-Phantom-Fp',
          'Access-Control-Max-Age': '86400'
        }
      });
    }
    // 统一JSON响应封装（所有返回自带跨域头）
    const resJson = (data, status = 200) => {
      return Response.json(data, {
        status,
        headers: {
          'Access-Control-Allow-Origin': '*',
          'Content-Type': 'application/json; charset=utf-8'
        }
      });
    };

    // ========== 反爬签名校验：带头才验，缺头放行（兼容其它页面/旧缓存） ==========
    if (path.startsWith('/api/')) {
      const pTs = request.headers.get('X-Phantom-Ts');
      const pNonce = request.headers.get('X-Phantom-Nonce');
      const pSign = request.headers.get('X-Phantom-Sign');
      const pFp = request.headers.get('X-Phantom-Fp');
      if (pTs && pNonce && pSign && pFp) {
        const ts = Number(pTs);
        if (!Number.isFinite(ts) || Math.abs(Date.now() - ts) > 5 * 60 * 1000) {
          return resJson({ code: 401, msg: '签名已过期' }, 401);
        }
        const clean = new URL(request.url);
        clean.searchParams.delete('_ts');
        clean.searchParams.delete('_nc');
        clean.searchParams.delete('_sig');
        const target = clean.pathname + clean.search;
        const bodyStr = ['GET', 'HEAD'].includes(request.method) ? '' : await request.clone().text();
        const expected = verifySign(request.method, target, bodyStr, ts, pNonce, pFp);
        if (expected !== pSign.toLowerCase()) {
          return resJson({ code: 401, msg: '签名校验失败' }, 401);
        }
      }
    }

    try {
      // ========== ✅ 核心修复：数据库实例兜底（解决prepare undefined） ==========
      // 【关键】这里的 DB 必须和你Worker绑定D1的「Variable name」完全一致！！！
      const DB = env.DB; 
      if (!DB) {
        return resJson({
          code: 500,
          msg: "数据库绑定失败！请检查Worker的D1绑定配置",
          error: "D1 database instance is undefined"
        }, 500);
      }

      // ========== App 更新检查：版本号匹配检测，按平台+架构返回下载链接 ==========
      // GET /api/app/update?version=1.2.1&platform=android&arch=arm64
      if (path === '/api/app/update' && request.method === 'GET') {
        const version = (url.searchParams.get('version') || '').replace(/^v/i, '');
        const platform = (url.searchParams.get('platform') || '').toLowerCase();
        const arch = (url.searchParams.get('arch') || '').toLowerCase();
        const hasUpdate = version !== APP_UPDATE.version;
        const forceUpdateVersion = (APP_UPDATE.forceUpdateVersion || '').replace(/^v/i, '');
        const forceUpdate =
          hasUpdate && !!forceUpdateVersion && version !== forceUpdateVersion;
        const platformArch = arch ? `${platform}-${arch}` : platform;
        const downloadUrl =
          APP_UPDATE.downloads[platformArch] || APP_UPDATE.downloads[platform] || '';
        return resJson({
          success: true,
          hasUpdate,
          forceUpdate,
          forceUpdateVersion,
          currentVersion: version,
          latestVersion: APP_UPDATE.version,
          platform,
          arch,
          downloadKey: APP_UPDATE.downloads[platformArch] ? platformArch : platform,
          downloadUrl,
          changelog: APP_UPDATE.changelog
        });
      }

      // ========== 流量上报：客户端传本机累计值，服务端按设备差值汇总 ==========
      // PUT /api/traffic/report  body: { username, p_token|v_token, device_id, device_name, up_total, down_total }
      if (path === '/api/traffic/report' && request.method === 'PUT') {
        const p = await request.json();
        const username = p.username;
        const deviceId = p.device_id;
        const deviceName = String(p.device_name || '').trim().slice(0, 80);
        const up = Math.max(0, Number(p.up_total) || 0);
        const down = Math.max(0, Number(p.down_total) || 0);
        if (!username || !deviceId) {
          return resJson({ code: 400, msg: '缺少参数' }, 400);
        }
        const user = await DB.prepare(
          'SELECT p_token, v_token, used_quota, quota_reset_date, monthly_quota, bonus_quota_monthly, bonus_expire_monthly, bonus_quota_annual, bonus_expire_annual FROM user WHERE username = ?'
        ).bind(username).first();
        const authed = user && ((p.p_token && p.p_token === user.p_token) ||
          (p.v_token && p.v_token === user.v_token));
        if (!authed) {
          return resJson({ code: 401, msg: '登录态无效' }, 401);
        }
        const dev = await DB.prepare(
          'SELECT up_total, down_total FROM traffic_devices WHERE device_id = ? AND username = ?'
        ).bind(deviceId, username).first();
        const delta = Math.max(0, up - (Number(dev?.up_total) || 0)) +
          Math.max(0, down - (Number(dev?.down_total) || 0));
        const now = new Date();
        let resetAt = user.quota_reset_date
          ? new Date(user.quota_reset_date.replace(' ', 'T') + 'Z')
          : null;
        let usedQuota = Number(user.used_quota) || 0;
        if (!resetAt || resetAt <= now) {
          usedQuota = 0;
          resetAt = new Date(Date.UTC(
            now.getUTCFullYear(), now.getUTCMonth() + 1, now.getUTCDate(),
            now.getUTCHours(), now.getUTCMinutes(), now.getUTCSeconds()
          ));
        }
        // 基础额度 = 月配额 + 未过期的额外流量（MB）
        const validDate = (v) => {
          if (!v) return false;
          const d = new Date(v.replace(' ', 'T') + 'Z');
          return d > now;
        };
        const baseMb = (Number(user.monthly_quota) || 0) +
          (validDate(user.bonus_expire_monthly) ? Number(user.bonus_quota_monthly) || 0 : 0) +
          (validDate(user.bonus_expire_annual) ? Number(user.bonus_quota_annual) || 0 : 0);
        const overflowBefore = Math.max(0, usedQuota - baseMb);
        usedQuota += delta / (1024 * 1024);
        const overflowAfter = Math.max(0, usedQuota - baseMb);
        // 超出基础额度的部分，按到期时间从早到晚扣临时流量包（GB）
        let packDeltaGb = (overflowAfter - overflowBefore) / 1024;
        const nowStr = now.toISOString().slice(0, 19).replace('T', ' ');
        const resetStr = resetAt.toISOString().slice(0, 19).replace('T', ' ');
        const batch = [
          DB.prepare(
            'INSERT INTO traffic_devices (device_id, username, device_name, up_total, down_total, updated_at) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT(device_id) DO UPDATE SET username = excluded.username, device_name = excluded.device_name, up_total = MAX(up_total, excluded.up_total), down_total = MAX(down_total, excluded.down_total), updated_at = excluded.updated_at'
          ).bind(deviceId, username, deviceName, up, down, nowStr),
        ];
        if (packDeltaGb > 0 && delta > 0) {
          const packs = await DB.prepare(
            'SELECT id, gb, used FROM traffic_packs WHERE username = ? AND expire > ? ORDER BY expire ASC, created_at ASC'
          ).bind(username, nowStr).all();
          for (const pack of packs.results || []) {
            if (packDeltaGb <= 0) break;
            const remain = Math.max(0, (Number(pack.gb) || 0) - (Number(pack.used) || 0));
            if (remain <= 0) continue;
            const take = Math.min(remain, packDeltaGb);
            batch.push(
              DB.prepare('UPDATE traffic_packs SET used = used + ? WHERE id = ?').bind(take, pack.id)
            );
            packDeltaGb -= take;
          }
        }
        batch.push(
          DB.prepare(
            'UPDATE user SET used_quota = ?, quota_reset_date = ?, temp_traffic_used = COALESCE((SELECT SUM(used) FROM traffic_packs WHERE username = ? AND expire > ?), 0) WHERE username = ?'
          ).bind(usedQuota, resetStr, username, nowStr, username)
        );
        await DB.batch(batch);
        const sums = await DB.prepare(
          'SELECT COALESCE(SUM(up_total), 0) AS up, COALESCE(SUM(down_total), 0) AS down FROM traffic_devices WHERE username = ?'
        ).bind(username).first();
        return resJson({
          code: 200, msg: 'ok',
          data: {
            used_quota: usedQuota,
            monthly_quota: user.monthly_quota,
            up_total: sums?.up || 0,
            down_total: sums?.down || 0,
            quota_reset_date: resetStr
          }
        });
      }

      // ========== 已连设备列表：按账号返回 traffic_devices 中的设备 ==========
      // POST /api/traffic/devices  body: { username, p_token|v_token }
      if (path === '/api/traffic/devices' && request.method === 'POST') {
        try {
          const p = await request.json();
          const username = p.username;
          const pToken = p.p_token;
          const vToken = p.v_token;
          if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);
          const user = await DB.prepare(
            'SELECT p_token, v_token FROM user WHERE username = ?'
          ).bind(username).first();
          const authed = user && ((pToken && pToken === user.p_token) ||
            (vToken && vToken === user.v_token));
          if (!authed) return resJson({ code: 401, msg: '登录态无效' }, 401);
          const devices = await DB.prepare(
            'SELECT device_id, device_name, up_total, down_total, updated_at FROM traffic_devices WHERE username = ? ORDER BY updated_at DESC'
          ).bind(username).all();
          return resJson({
            code: 200, msg: 'ok',
            data: {
              devices: (devices.results || []).map((d) => ({
                device_id: d.device_id,
                device_name: String(d.device_name || '').trim() || d.device_id,
                up_total: Number(d.up_total) || 0,
                down_total: Number(d.down_total) || 0,
                updated_at: d.updated_at || null
              }))
            }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '查询设备失败', error: err.message }, 500);
        }
      }

      // ========== talangya 商品代理（绕过CORS，原样返回） ==========
      if (path === '/api/talangya/commodity' && request.method === 'GET') {
        const r = await talangyaFetch(env, '/user/api/index/commodity?categoryId=0&compact=1', { accept: 'application/json, text/javascript, */*; q=0.01' });
        const data = await r.text();
        return new Response(data, {
          headers: { 'Access-Control-Allow-Origin': '*', 'Content-Type': 'application/json; charset=utf-8' }
        });
      }

      // ========== talangya 商品详情代理（绕过CORS，原样返回，含 description） ==========
      if (path === '/api/talangya/commodityDetail' && request.method === 'GET') {
        try {
          const commodityId = url.searchParams.get('commodityId') || url.searchParams.get('commodity_id') || url.searchParams.get('id');
          if (!commodityId) {
            return resJson({ code: 400, msg: '缺少 commodityId 参数' }, 400);
          }
          const r = await talangyaFetch(env, '/user/api/index/commodityDetail?commodityId=' + encodeURIComponent(commodityId));
          const text = await r.text();
          return new Response(text, {
            headers: { 'Access-Control-Allow-Origin': '*', 'Content-Type': 'application/json; charset=utf-8' }
          });
        } catch (err) {
          console.error('Talangya commodityDetail error:', err);
          return resJson({ code: 500, msg: '获取商品详情失败', error: err.message }, 500);
        }
      }

      // ========== talangya 下单代理（绕过CORS，原样下单并把 secret 返回前端） ==========
      if (path === '/api/talangya/order' && request.method === 'POST') {
        let itemId = '';
        let username = '';
        const notice = async (status, err = '', extra = '') => {
          const msg = `🛒 账号下单：用户 ${username || '-'}，商品ID ${itemId}，状态 ${status}，报错 ${err || '无'}${extra}`;
          await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
            .bind('immmor', msg, new Date().toISOString().slice(0, 19).replace('T', ' '))
            .run();
          await notifyAdmin('账号下单结果', msg);
        };
        try {
          const p = await request.json();
          itemId = p.item_id || p.commodity_id || p.id;
          username = p.username || '';
          if (!itemId) {
            await notice('参数错误', '缺少 item_id 参数');
            return resJson({ code: 400, msg: '缺少 item_id 参数' }, 400);
          }
          const body = new URLSearchParams({
            item_id: String(itemId),
            commodity_id: String(itemId),
            pay_id: p.pay_id || '1',
            race: p.race || '',
            card_id: p.card_id || '0',
            device: p.device || '0',
            from: p.from || '0',
            num: p.num || '1',
            contact: p.contact || '',
            coupon: p.coupon || '',
            password: p.password || '',
            captcha: p.captcha || ''
          }).toString();
          const r = await talangyaFetch(env, '/user/api/order/trade', { method: 'POST', body });
          const text = await r.text();
          let json = null;
          try { json = JSON.parse(text); } catch {}

          const ok = json && json.code === 200 && !!json.data;
          await notice(
            json?.code ?? r.status,
            json?.error || (!ok && (json?.msg || text.slice(0, 300))),
            ok ? `，订单号 ${json.data.tradeNo || ''}，卡密 ${json.data.secret || ''}` : ''
          );
          if (!json) return new Response(text, { headers: { 'Access-Control-Allow-Origin': '*', 'Content-Type': 'application/json; charset=utf-8' } });
          if (ok) return resJson({ code: 200, msg: json.msg || '下单成功', secret: json.data.secret, tradeNo: json.data.tradeNo, amount: json.data.amount, data: json.data });
          return resJson(json);
        } catch (err) {
          console.error('Talangya order error:', err);
          await notice('异常', err.message || String(err));
          return resJson({ code: 500, msg: '下单失败', error: err.message }, 500);
        }
      }

      // ========== smsactivate 国家/号码列表代理（绕过CORS，原样返回） ==========
      // GET /api/smsactivate/countries?service=34  ->  返回指定服务下可购国家/号码（含价格与库存，形如你贴的数组）
      // 严格按 smsactivate/get_numbers.js 的请求格式去请求上游：路径 /api/getServices/{service} + 同款请求头/cookie
      if (path === '/api/smsactivate/countries' && request.method === 'GET') {
        try {
          const service = url.searchParams.get('service') || '34';
          const r = await smsFetch(env, `/api/getServices/${service}`);
          const text = await r.text();
          // 上游非 200（如 cookie 过期被踢到登录页）时不把登录页 HTML 当数据返回，给出明确错误
          if (!r.ok) {
            console.error('smsactivate upstream status:', r.status, text.slice(0, 200));
            return resJson({ code: r.status, msg: '上游返回异常', raw: text.slice(0, 300) }, r.status);
          }
          return new Response(text, {
            headers: { 'Access-Control-Allow-Origin': '*', 'Content-Type': 'application/json; charset=utf-8' }
          });
        } catch (err) {
          console.error('smsactivate countries error:', err);
          return resJson({ code: 500, msg: '获取国家/号码列表失败', error: err.message }, 500);
        }
      }

      // ========== smsactivate 下单获取真实号码（绕过CORS，原样返回） ==========
      // POST /api/smsactivate/order  body: { "id": "3536", "username": "xx", "cost": 1.2 }
      // 严格按 smsactivate/buy_number.js 的请求格式去请求上游 /api/getNumber/{id}
      if (path === '/api/smsactivate/order') {
        try {
          let id = url.searchParams.get('id'), username = '', cost = 0;
          if (request.method === 'POST') {
            try { const b = await request.json(); if (b?.id) id = b.id; username = b?.username || ''; cost = Number(b?.cost) || 0; } catch {}
          }
          if (!id) {
            return resJson({ code: 400, msg: '缺少 id 参数（国家列表返回的 id）' }, 400);
          }
          const u = await DB.prepare('SELECT balance FROM user WHERE username = ?').bind(username).first();
          if (u && Number(u.balance) < cost) return resJson({ code: 400, msg: '余额不足' }, 400);
          const r = await smsFetch(env, `/api/getNumber/${id}`);
          const text = await r.text();
          if (!r.ok) {
            console.error('smsactivate order upstream status:', r.status, text.slice(0, 200));
            return resJson({ code: r.status, msg: '上游返回异常', raw: text.slice(0, 300) }, r.status);
          }
          const now = new Date().toISOString().slice(0, 19).replace('T', ' ');
          const msg = `🆕 接码下单：用户 ${username || '-'}，国家ID ${id}，上游返回：${text.slice(0, 300)}`;
          await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
            .bind('immmor', msg, now)
            .run();
          await notifyAdmin('接码下单', msg);
          return new Response(text, {
            headers: { 'Access-Control-Allow-Origin': '*', 'Content-Type': 'application/json; charset=utf-8' }
          });
        } catch (err) {
          console.error('smsactivate order error:', err);
          return resJson({ code: 500, msg: '下单获取号码失败', error: err.message }, 500);
        }
      }

      // ========== smsactivate 释放号码并退款（绕过CORS，原样返回） ==========
      // POST /api/smsactivate/release  body: { "id": "70556" }  （id 为下单返回的 smsactive 订单 id）
      // 严格按 smsactivate/cancel_number.js 的请求格式去请求上游 /api/cancelNumber/{id}
      if (path === '/api/smsactivate/release') {
        try {
          let id = url.searchParams.get('id');
          if (request.method === 'POST') {
            try { const body = await request.json(); if (body && body.id) id = body.id; } catch {}
          }
          if (!id) {
            return resJson({ code: 400, msg: '缺少 id 参数（下单返回的订单 id）' }, 400);
          }
          const r = await smsFetch(env, `/api/cancelNumber/${id}`);
          const text = await r.text();
          if (!r.ok) {
            console.error('smsactivate release upstream status:', r.status, text.slice(0, 200));
            return resJson({ code: r.status, msg: '上游返回异常', raw: text.slice(0, 300) }, r.status);
          }
          return new Response(text, {
            headers: { 'Access-Control-Allow-Origin': '*', 'Content-Type': 'application/json; charset=utf-8' }
          });
        } catch (err) {
          console.error('smsactivate release error:', err);
          return resJson({ code: 500, msg: '释放号码失败', error: err.message }, 500);
        }
      }

      // ========== smsactivate 号码列表/状态查询（绕过CORS，原样返回） ==========
      // GET /api/smsactivate/numbers  ->  返回账户下所有号码（含 number / code / status / id / service 等）
      // 严格按 smsactivate/numbers.js 的请求格式去请求上游 /api/numbers
      // ponytail: 与其余 smsactivate 接口共用 smsFetch，401 自动重新登录换 cookie
      if (path === '/api/smsactivate/numbers' && request.method === 'GET') {
        try {
          const r = await smsFetch(env, '/api/numbers');
          const text = await r.text();
          if (!r.ok) {
            console.error('smsactivate numbers upstream status:', r.status, text.slice(0, 200));
            return resJson({ code: r.status, msg: '上游返回异常', raw: text.slice(0, 300) }, r.status);
          }
          return new Response(text, {
            headers: { 'Access-Control-Allow-Origin': '*', 'Content-Type': 'application/json; charset=utf-8' }
          });
        } catch (err) {
          console.error('smsactivate numbers error:', err);
          return resJson({ code: 500, msg: '查询号码列表失败', error: err.message }, 500);
        }
      }

      // ========== 无头浏览器抓取页面文字接口（Browser Run Quick Actions，无需 npm 依赖） ==========
      // GET /api/baidu-text?url=https://www.baidu.com （url 可选，默认百度）
      // 依赖：控制台已添加 Browser Run binding（名称 BROWSER），且兼容日期 >= 2026-03-24
      if (path === '/api/baidu-text' && request.method === 'GET') {
        const target = url.searchParams.get('url') || 'https://www.baidu.com';
        if (!env.BROWSER) {
          return resJson({
            success: false,
            message: '浏览器服务未配置！请在 Cloudflare 控制台为该 Worker 添加 Browser Run binding（Variable name 填 BROWSER），并确认兼容日期 >= 2026-03-24'
          }, 500);
        }
        try {
          const resp = await env.BROWSER.quickAction('content', {
            url: target,
            gotoOptions: { waitUntil: 'networkidle2' },
            rejectResourceTypes: ['image', 'stylesheet', 'font'],
            userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/151.0.0.0 Safari/537.36'
          });
          const json = await resp.json();
          if (!json.success) {
            const errs = json.errors || [];
            const isRateLimit = errs.some(e => e.code === 2001 || e.code === 429 || String(e.message || '').toLowerCase().includes('rate limit'));
            return resJson({
              success: false,
              message: isRateLimit
                ? '浏览器服务调用过于频繁（免费版每10秒限1次 / 每天限10分钟），请稍等10秒再试或升级 Workers Paid'
                : '浏览器抓取失败',
              errors: errs
            }, isRateLimit ? 429 : 500);
          }
          const html = json.result.html || '';
          const titleMatch = html.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
          const title = titleMatch ? titleMatch[1].trim() : '';
          // 提取纯文字：去 script/style/注释/标签/HTML实体，合并空白
          const text = html
            .replace(/<script[\s\S]*?<\/script>/gi, ' ')
            .replace(/<style[\s\S]*?<\/style>/gi, ' ')
            .replace(/<!--[\s\S]*?-->/g, ' ')
            .replace(/<[^>]+>/g, ' ')
            .replace(/&nbsp;/gi, ' ')
            .replace(/&amp;/gi, '&')
            .replace(/&lt;/gi, '<')
            .replace(/&gt;/gi, '>')
            .replace(/&quot;/gi, '"')
            .replace(/\s+/g, ' ')
            .trim();
          return resJson({
            success: true,
            title,
            url: json.result.url || target,
            textLength: text.length,
            text,
            timeMs: json.result.timeMs || 0,
            fetchedAt: new Date().toISOString()
          });
        } catch (e) {
          return resJson({ success: false, message: '浏览器抓取失败', error: e.message }, 500);
        }
      }

      // ========== 发送邮箱验证码接口 ==========
      if (path === '/api/send-verify-code' && request.method === 'POST') {
        const params = await request.json();
        const { email, site } = params;

        if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
          return resJson({ success: false, message: '请输入有效的邮箱地址！' }, 400);
        }

        // 滑动窗口限流：同一邮箱 / 同一 IP 10 分钟内最多发 5 / 10 次验证码，防刷接口
        const sendIp = request.headers.get('CF-Connecting-IP') || 'unknown';
        const rlEmail = await rateLimit(env, 'sendcode:email:' + email, 5, 600);
        if (!rlEmail.allowed) {
          return resJson({ success: false, message: `验证码发送过于频繁，请 ${rlEmail.retryAfter} 秒后再试！` }, 429);
        }
        const rlSendIp = await rateLimit(env, 'sendcode:ip:' + sendIp, 10, 600);
        if (!rlSendIp.allowed) {
          return resJson({ success: false, message: `请求过于频繁，请 ${rlSendIp.retryAfter} 秒后再试！` }, 429);
        }

        // 发送冷却（60s）：独立 key，不占用验证码本身的有效期
        const ttl = await redis(env, 'TTL', `verify_code_cd_${email}`);
        if (ttl > 0) {
          return resJson({ success: false, message: `请 ${ttl} 秒后再试！` }, 429);
        }

        // 生成6位数字验证码：有效期 5 分钟；发送冷却 key 60 秒
        const verifyCode = Math.floor(100000 + Math.random() * 900000).toString();
        await redis(env, 'SET', `verify_code_${email}`, verifyCode, 'EX', 300);
        await redis(env, 'SET', `verify_code_cd_${email}`, '1', 'EX', 60);

        // 通过 Resend 发送验证码
        const RESEND_API_KEY = env.RESEND_API_KEY;
        if (!RESEND_API_KEY) {
          return resJson({ success: false, message: '邮件服务未配置，请联系管理员！' }, 500);
        }

        const emailSubject = 'PHANTOM VPN - 邮箱验证码';
        const emailHtml = `
          <div style="font-family: monospace; background: #050505; color: #00ff41; padding: 20px; max-width: 500px;">
            <h2 style="color: #00ff41; border-bottom: 1px solid #333; padding-bottom: 10px;">PHANTOM VPN</h2>
            <p style="color: #fff;">您的邮箱验证码是：</p>
            <div style="background: #111; border: 1px solid #00ff41; padding: 15px; text-align: center; margin: 20px 0;">
              <span style="font-size: 32px; font-weight: bold; letter-spacing: 8px; color: #00ff41;">${verifyCode}</span>
            </div>
            <p style="color: #888; font-size: 12px;">此验证码有效期为 5 分钟，请勿泄露给他人。</p>
            <p style="color: #888; font-size: 12px;">如果您没有请求此验证码，请忽略此邮件。</p>
          </div>
        `;

        try {
          const resendResponse = await fetch('https://api.resend.com/emails', {
            method: 'POST',
            headers: {
              'Authorization': `Bearer ${RESEND_API_KEY}`,
              'Content-Type': 'application/json'
            },
            body: JSON.stringify({
              from: 'PHANTOM VPN <noreply@phantom.funbua.uk>',
              to: [email],
              subject: emailSubject,
              html: emailHtml
            })
          });

          if (!resendResponse.ok) {
            const errorData = await resendResponse.json().catch(() => ({}));
            console.error('Resend API 错误:', errorData);
            return resJson({ success: false, message: '邮件发送失败，请稍后重试！' }, 500);
          }

          const nowStr = new Date().toISOString().slice(0, 19).replace('T', ' ');
          const verifyMsg = '用户 ' + email + ' 点击了获取验证码' + (site ? ' | site: ' + site : '');
          await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)').bind('immmor', verifyMsg, nowStr).run();
          await notifyAdmin('获取验证码', verifyMsg);

          return resJson({ success: true, message: '验证码已发送到您的邮箱！' });
        } catch (e) {
          console.error('发送邮件异常:', e);
          return resJson({ success: false, message: '邮件发送失败，请稍后重试！' }, 500);
        }
      }

      // ========== 验证邮箱验证码接口 ==========
      if (path === '/api/verify-code' && request.method === 'POST') {
        const params = await request.json();
        const { email, code } = params;

        if (!email || !code) {
          return resJson({ success: false, error: 'VERIFY_EMPTY', message: '邮箱和验证码不能为空！' }, 400);
        }

        const storedCode = await redis(env, 'GET', `verify_code_${email}`);

        if (!storedCode) {
          // key 不存在 = 未获取或已自动过期（Redis TTL）
          return resJson({ success: false, error: 'VERIFY_EXPIRED', message: '请先获取验证码，或验证码已过期！' }, 400);
        }

        if (storedCode !== code) {
          return resJson({ success: false, error: 'VERIFY_CODE_ERROR', message: '验证码错误！' }, 400);
        }

        // 验证成功：删除验证码，写入已验证标记（1分钟自动过期，用于注册校验）
        await redis(env, 'DEL', `verify_code_${email}`);
        await redis(env, 'SET', `verify_passed_${email}`, String(Date.now()), 'EX', 60);

        return resJson({ success: true, message: '验证成功！' });
      }

      // ========== mojie 通用上游代理（复用：所有 mojie 接口都走这里） ==========
      // 固定会话令牌 cw_conversation（从原 mojie/*.js 抓包得到；上游必须带，否则 403/1003；过期需更新）
      const MJ_CONV_47 = 'lang=zh-cn; cw_conversation=eyJhbGciOiJIUzI1NiJ9.eyJzb3VyY2VfaWQiOiI0MDIwMWI0MC1kOWY5LTRhZjItOTlkNS1hYzI4YjYzMGQ0MWIiLCJpbmJveF9pZCI6MSwiZXhwIjoxODA1MzUyODYzLCJpYXQiOjE3ODk4MDA4NjN9.m33pMqtkZmVif4eTAJ1MWViaJfyXAOWfoJtzRE2FPOA';
      const MJ_CONV_43 = 'lang=zh-cn; cw_conversation=eyJhbGciOiJIUzI1NiJ9.eyJzb3VyY2VfaWQiOiJiMjUzNmYwNC03MTQ1LTQ3Y2UtYjk0Mi0zNzFjMDhlNzdiOTIiLCJpbmJveF9pZCI6MSwiZXhwIjoxODA5NTczNDA2LCJpYXQiOjE3OTQwMjE0MDZ9._emuRLQpTVeqTjpLjuCmK1T8-guJdYoL15GgUKpwGZ0';
      async function mjProxy(targetUrl, opts = {}) {
        const method = opts.method || 'GET';
        const u = new URL(targetUrl);
        const headers = Object.assign({
          'accept': '*/*',
          'accept-language': 'zh-CN,zh;q=0.9',
          'user-agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/153.0.0.0 Safari/537.36',
          'origin': `https://${u.host}`,
          'referer': `https://${u.host}/`
        }, opts.extraHeaders || {});
        // 组装 cookie：固定会话令牌 cw_conversation（部分上游必须带，否则 403/1003）+ 调用方透传的登录态
        let cookieStr = opts.convCookie || '';
        const incomingCookie = request.headers.get('x-mj-cookie') || request.headers.get('cookie');
        if (opts.passCookies !== false && incomingCookie) {
          cookieStr += (cookieStr ? '; ' : '') + incomingCookie;
        }
        if (cookieStr) headers['cookie'] = cookieStr;

        const init = { method, headers };
        if (opts.body !== undefined) {
          init.body = opts.body;
        } else if (method !== 'GET' && method !== 'HEAD') {
          init.body = await request.text();
        }
        const r = await fetch(targetUrl, init);
        if (opts.extractCookie) {
          const setCookie = r.headers.get('set-cookie') || '';
          const text = await r.text();
          // 优先取响应体里的 cookie 字段，取不到则回退到 set-cookie 响应头
          let cookie = setCookie;
          try { const j = JSON.parse(text); if (j && j.cookie) cookie = j.cookie; } catch (e) {}
          return resJson({ success: true, cookie, status: r.status, raw: text });
        }
        const ct = r.headers.get('content-type') || 'application/json; charset=utf-8';
        const text = await r.text();
        return new Response(text, {
          status: r.status,
          headers: { 'Access-Control-Allow-Origin': '*', 'Content-Type': ct }
        });
      }

      // ========== mojie 登录：接收 email/password，返回 cookie ==========
      if (path === '/api/mj/login' && request.method === 'POST') {
        try {
          const ct = request.headers.get('content-type') || '';
          let email, password;
          if (ct.includes('application/json')) {
            const p = await request.json();
            email = p.email; password = p.password;
          } else {
            const p = await request.formData();
            email = p.get('email'); password = p.get('password');
          }
          if (!email || !password) return resJson({ success: false, message: '缺少 email 或 password' }, 400);
          const body = `email=${encodeURIComponent(email)}&password=${encodeURIComponent(password)}`;
          return await mjProxy('https://mojie.app/api/?action=login', {
            method: 'POST',
            body,
            extraHeaders: {
              'content-type': 'application/x-www-form-urlencoded',
              'origin': 'https://mojie.app',
              'referer': 'https://mojie.app/login',
              'priority': 'u=1, i',
              'sec-ch-ua': '"Google Chrome";v="153", "Not_A Brand";v="8", "Chromium";v="153"',
              'sec-ch-ua-mobile': '?0',
              'sec-ch-ua-platform': '"macOS"',
              'sec-fetch-dest': 'empty',
              'sec-fetch-mode': 'cors',
              'sec-fetch-site': 'same-origin'
            },
            convCookie: MJ_CONV_47,
            extractCookie: true
          });
        } catch (err) {
          return resJson({ success: false, message: 'mj login 失败: ' + (err && err.message || err) }, 500);
        }
      }

      // ========== mojie 注册 ==========
      if (path === '/api/mj/register' && request.method === 'POST') {
        try {
          return await mjProxy('https://mojie.app/api/?action=register', {
            method: 'POST',
            extraHeaders: {
              'content-type': request.headers.get('content-type') || 'application/x-www-form-urlencoded',
              'origin': 'https://mojie.app',
              'referer': 'https://mojie.app/register',
              'x-requested-with': 'XMLHttpRequest'
            },
            convCookie: MJ_CONV_43
          });
        } catch (err) {
          return resJson({ success: false, message: 'mj register 失败: ' + (err && err.message || err) }, 500);
        }
      }

      // ========== mojie 重置安全（GET，需登录 cookie） ==========
      if (path === '/api/mj/reset-security' && request.method === 'GET') {
        try {
          return await mjProxy('https://mojie.app/api?action=resetSecurity', {
            method: 'GET',
            extraHeaders: {
              'referer': 'https://mojie.app/profile',
              'x-requested-with': 'XMLHttpRequest'
            },
            convCookie: MJ_CONV_43
          });
        } catch (err) {
          return resJson({ success: false, message: 'mj reset-security 失败: ' + (err && err.message || err) }, 500);
        }
      }

      // ========== mojie 获取提示文案（GET，需登录 cookie） ==========
      if (path === '/api/mj/get-tips' && request.method === 'GET') {
        try {
          return await mjProxy('https://mojie.app/api?action=gettipsbody', {
            method: 'GET',
            extraHeaders: {
              'referer': 'https://mojie.app/dashboard',
              'x-requested-with': 'XMLHttpRequest'
            },
            convCookie: MJ_CONV_43
          });
        } catch (err) {
          return resJson({ success: false, message: 'mj get-tips 失败: ' + (err && err.message || err) }, 500);
        }
      }

      // ========== mojie 仪表盘/用量（GET，返回 HTML，需登录 cookie） ==========
      if (path === '/api/mj/dashboard' && request.method === 'GET') {
        try {
          return await mjProxy('https://mojie.app/dashboard', {
            method: 'GET',
            extraHeaders: {
              'referer': 'https://mojie.app/dashboard',
              'sec-fetch-dest': 'document',
              'sec-fetch-mode': 'navigate',
              'upgrade-insecure-requests': '1'
            },
            convCookie: MJ_CONV_43
          });
        } catch (err) {
          return resJson({ success: false, message: 'mj dashboard 失败: ' + (err && err.message || err) }, 500);
        }
      }

      // ========== mojie 订阅下载（GET，返回 base64 订阅原文） ==========
      if (path === '/api/mj/subscribe' && request.method === 'GET') {
        try {
          return await mjProxy('https://mojie.funbua.uk/api/v1/client/subscribe?token=063f74b0f31345b67555d6f3b94ae3dd', {
            method: 'GET'
          });
        } catch (err) {
          return resJson({ success: false, message: 'mj subscribe 失败: ' + (err && err.message || err) }, 500);
        }
      }

      // ========== 布隆过滤器回填（运维调用一次：把已存在用户名写入 bf_user；跑完置 bf_user_init=1 启用拒绝优化） ==========
      if (path === '/api/bf-backfill' && request.method === 'POST') {
        const bk = request.headers.get('x-bf-key');
        if (!env.BF_BACKFILL_KEY || bk !== env.BF_BACKFILL_KEY) {
          return resJson({ success: false, message: 'forbidden' }, 403);
        }
        const cursor = parseInt(url.searchParams.get('cursor') || '0', 10) || 0;
        const rows = await DB.prepare('SELECT rowid, username FROM user WHERE rowid > ? ORDER BY rowid LIMIT 500').bind(cursor).all();
        const list = (rows && rows.results) || [];
        for (const r of list) { if (r.username) await BFAdd(env, 'bf_user', r.username); }
        const done = list.length < 500;
        if (done) { try { await redis(env, 'SET', 'bf_user_init', '1'); } catch (e) {} }
        const next = done ? null : (list.length ? list[list.length - 1].rowid : cursor);
        return resJson({ success: true, processed: list.length, nextCursor: next, done });
      }

      // ========== 注册接口（核心）→ 用户名密码注册 ==========
      if (path === '/api/register' && request.method === 'POST') {
        const params = await request.json();
        const { username, password, inviteCode, securityAnswer, source, site, priceParam, fromGoogle, fromGithub, web3Address, sliderVerified, textVerified, audioVerified, faceDescriptor } = params;
        
        // 滑动窗口限流：同一 IP 1 小时内最多注册 5 次，防批量注册/机器刷号
        const regIp = request.headers.get('CF-Connecting-IP') || 'unknown';
        const rlReg = await rateLimit(env, 'register:ip:' + regIp, 5, 3600);
        if (!rlReg.allowed) {
          return resJson({ success: false, message: `注册过于频繁，请 ${rlReg.retryAfter} 秒后再试！` }, 429);
        }

        // 统一用小写处理 web3 地址
        const web3AddressLower = web3Address ? web3Address.toLowerCase() : '';
        
        if (!username || !password) {
          return resJson({ success: false, message: '用户名和密码不能为空！' }, 400);
        }

        // 校验邮箱格式：只能包含一个 @，且 @ 前后必须有内容
        const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
        if (!emailRegex.test(username)) {
          return resJson({ success: false, message: '邮箱格式不正确！' }, 400);
        }

        // 校验验证码：必须完成邮箱验证后才能注册（谷歌/GitHub 登录、滑块验证、图片文字验证、声音验证 跳过此检查）
        if (!fromGoogle && !fromGithub && !sliderVerified && !textVerified && !audioVerified) {
          const verifyPassed = await redis(env, 'GET', `verify_passed_${username}`);
          if (!verifyPassed) {
            // key 不存在 = 未验证或已自动过期（Redis TTL）
            return resJson({ success: false, error: 'VERIFY_EXPIRED', message: '请先完成邮箱验证，或验证已过期，请重新验证！' }, 400);
          }
        }

        // 检查用户是否已存在
        const existingUser = await DB
          .prepare('SELECT username FROM user WHERE username = ?')
          .bind(username)
          .first();

        if (existingUser) {
          return resJson({ success: false, error: 'EMAIL_REGISTERED', message: '该邮箱已注册！' }, 409);
        }

        // 生成唯一的6位邀请码（字母+数字）
        const generateInviteCode = () => {
          const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
          let code = '';
          for (let i = 0; i < 6; i++) {
            code += chars.charAt(Math.floor(Math.random() * chars.length));
          }
          return code;
        };

        // 确保邀请码唯一
        let userInviteCode = generateInviteCode();
        let isUnique = false;
        let attempts = 0;

        while (!isUnique && attempts < 10) {
          const existingInvite = await DB
            .prepare('SELECT * FROM user WHERE invite_code = ?')
            .bind(userInviteCode)
            .first();

          if (!existingInvite) {
            isUnique = true;
          } else {
            userInviteCode = generateInviteCode();
            attempts++;
          }
        }

        if (!isUnique) {
          return resJson({ success: false, message: '邀请码生成失败，请重试！' }, 500);
        }

        let finalBalance = 0;

        let inviterUsername = null;

        // 如果提供了邀请码，检查邀请人是否存在并给予奖励
        if (inviteCode) {
          const inviterUser = await DB
            .prepare('SELECT * FROM user WHERE invite_code = ?')
            .bind(inviteCode)
            .first();

          if (inviterUser) {
            inviterUsername = inviterUser.username;
            // 被邀请人奖励2元
            finalBalance = 2;

            // 邀请人奖励2元
            await DB
              .prepare('UPDATE user SET balance = balance + 2 WHERE username = ?')
              .bind(inviterUser.username)
              .run();

            const now = new Date().toISOString().slice(0, 19).replace('T', ' ');

            // 给被邀请人发送奖励通知
            await DB
              .prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
              .bind(username, nt({
                cn: `您使用邀请码 ${inviteCode} 注册成功，获得奖励 2 元`,
                en: `You registered using invite code ${inviteCode} and received a ¥2 reward`,
                jp: `招待コード ${inviteCode} を使用して登録し、2元の報酬を獲得しました`,
                kr: `초대 코드 ${inviteCode}를 사용하여 등록하고 2위안 보상을 받았습니다`,
                es: `Se registró con el código de invitación ${inviteCode} y recibió una recompensa de ¥2`,
                vi: `Bạn đã đăng ký bằng mã mời ${inviteCode} và nhận được phần thưởng 2 ¥`,
                ar: `لقد سجلت باستخدام رمز الدعوة ${inviteCode} وحصلت على مكافأة ¥2`,
                ru: `Вы зарегистрировались с кодом приглашения ${inviteCode} и получили вознаграждение ¥2`
              }), now)
              .run();

            // 给邀请人发送奖励通知
            await DB
              .prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
              .bind(inviterUser.username, nt({
                cn: `您的邀请用户 ${username} 已注册，您获得奖励 2 元`,
                en: `Your invitee ${username} has registered, you received a ¥2 reward`,
                jp: `招待したユーザー ${username} が登録しました。2元の報酬を獲得しました`,
                kr: `초대한 사용자 ${username} 님이 등록했습니다. 2위안 보상을 받았습니다`,
                es: `Su invitado ${username} se ha registrado, recibió una recompensa de ¥2`,
                vi: `Người được mời ${username} đã đăng ký, bạn nhận được phần thưởng 2 ¥`,
                ar: `قام المدعو ${username} بالتسجيل، لقد حصلت على مكافأة ¥2`,
                ru: `Приглашенный вами пользователь ${username} зарегистрировался, вы получили вознаграждение ¥2`
              }), now)
              .run();

            // 通知immmor有人邀请注册（邀请人不是immmor时才发）
            if (inviterUser.username !== 'immmor') {
              await DB
                .prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
                .bind('immmor', nt({
                  cn: `用户 ${inviterUser.username} 成功邀请了 ${username} 注册`,
                  en: `User ${inviterUser.username} successfully invited ${username} to register`,
                  jp: `ユーザー ${inviterUser.username} が ${username} を招待して登録しました`,
                  kr: `사용자 ${inviterUser.username} 님이 ${username} 님을 초대하여 등록했습니다`,
                  es: `El usuario ${inviterUser.username} invitó exitosamente a ${username} a registrarse`,
                  vi: `Người dùng ${inviterUser.username} đã mời ${username} đăng ký thành công`,
                  ar: `قام المستخدم ${inviterUser.username} بدعوة ${username} للتسجيل بنجاح`,
                  ru: `Пользователь ${inviterUser.username} успешно пригласил ${username} зарегистрироваться`
                }), now)
                .run();
              await notifyAdmin('邀请注册', `用户 ${inviterUser.username} 成功邀请了 ${username} 注册`);
            }
          }
        }

        // 构建价格方案：如果提供了priceParam，使用对应的预定义价格
        const pricePlans = {
          'o': { monthly_original: 12, monthly_discount: 10, annual_original: 144, annual_discount: 100, annual_savings: 44 },
          't': { monthly_original: 25, monthly_discount: 20, annual_original: 300, annual_discount: 200, annual_savings: 100 },
          't3': { monthly_original: 37.5, monthly_discount: 30, annual_original: 450, annual_discount: 350, annual_savings: 100 },
          'f4': { monthly_original: 50, monthly_discount: 40, annual_original: 600, annual_discount: 450, annual_savings: 150 },
          'f': { monthly_original: 62.5, monthly_discount: 50, annual_original: 750, annual_discount: 550, annual_savings: 200 },
          's': { monthly_original: 75, monthly_discount: 60, annual_original: 900, annual_discount: 650, annual_savings: 250 },
          's7': { monthly_original: 87.5, monthly_discount: 70, annual_original: 1050, annual_discount: 750, annual_savings: 300 },
          'e': { monthly_original: 100, monthly_discount: 80, annual_original: 1200, annual_discount: 850, annual_savings: 350 },
          'n': { monthly_original: 112.5, monthly_discount: 90, annual_original: 1350, annual_discount: 950, annual_savings: 400 },
          't10': { monthly_original: 125, monthly_discount: 100, annual_original: 1500, annual_discount: 1050, annual_savings: 450 }
        };

        let pricePlanStr;
        if (priceParam && pricePlans[priceParam]) {
          pricePlanStr = JSON.stringify(pricePlans[priceParam]);
        } else {
          const defaultPrice = { monthly_original: 12, monthly_discount: 10, annual_original: 144, annual_discount: 100, annual_savings: 44 };
          const linkRows = await DB.prepare('SELECT key, value FROM link WHERE key LIKE ?').bind('price_%').all();
          linkRows.results.forEach(r => { if (r.value) defaultPrice[r.key.replace('price_', '')] = parseFloat(r.value); });
          pricePlanStr = JSON.stringify(defaultPrice);
        }

        // 根据前端传入的 t 参数决定 trusted：yes(信任)/try(需审核)/no(隐藏支付宝人工)，默认 no
        const tParam = String(params.t || '').toLowerCase();
        const notTrustedValue = ['yes', 'try', 'no'].includes(tParam) ? tParam : 'no';

        // 原子插入：利用数据库 UNIQUE 约束防止并发重复注册
        // 不再单独 SELECT 检查，直接 INSERT，由数据库保证原子性
        // 给新用户分配一张唯一卡号（站点装饰卡用）
        const newCardNumber = await pickUniqueCardNumber(DB);

        let result;
        try {
          result = await DB
            .prepare('INSERT INTO user (username, password, balance, v_expire_date, learn_vip_expire_date, monthly_quota, max_devices, used_quota, quota_reset_date, invite_code, v_token, v_link_clash, v_link_v2ray, price_plan, survey, security_answer, fetch_link, source, site, trusted, auto_rewn, vorders, web3_address, card_number) VALUES (?, ?, ?, NULL, NULL, 153600, 3, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?)')
            .bind(username, password, finalBalance, new Date().toISOString().slice(0, 19).replace('T', ' '), userInviteCode, '', '', '', pricePlanStr, '{}', securityAnswer || '', '[]', source || '', site || '', notTrustedValue, '[]', web3AddressLower || '', newCardNumber)
            .run();
        } catch (e) {
          // 捕获 UNIQUE 约束冲突 → 用户名已存在（并发注册竞争时触发）
          if (e.message && (e.message.includes('UNIQUE') || e.message.includes('constraint') || e.message.includes('duplicate'))) {
            return resJson({ success: false, error: 'USERNAME_EXISTS', message: '用户名已存在！' }, 409);
          }
          console.error('注册插入失败:', e);
          return resJson({ success: false, message: '注册失败，请重试！' }, 500);
        }

        if (result.success) {
          // 注册成功，清理验证标记
          await redis(env, 'DEL', `verify_passed_${username}`);

          // 注册时可选录入人脸：校验通过后保存 128 维特征向量
          if (faceDescriptor && Array.isArray(faceDescriptor) && faceDescriptor.length === 128 && faceDescriptor.every(n => typeof n === 'number')) {
            await DB.prepare('UPDATE user SET face_descriptor = ? WHERE username = ?').bind(JSON.stringify(faceDescriptor), username).run();
          }

          const now = new Date().toISOString().slice(0, 19).replace('T', ' ');

          // 注册验证方式标签（按语言），用于管理员通知区分来源
          const verifyMethod = fromGoogle ? { cn: '谷歌登录', en: 'Google login', jp: 'Googleログイン', kr: 'Google 로그인', es: 'Inicio de sesión de Google', vi: 'Đăng nhập Google', ar: 'تسجيل دخول Google', ru: 'Вход через Google' }
            : fromGithub ? { cn: 'GitHub登录', en: 'GitHub login', jp: 'GitHubログイン', kr: 'GitHub 로그인', es: 'Inicio de sesión de GitHub', vi: 'Đăng nhập GitHub', ar: 'تسجيل دخول GitHub', ru: 'Вход через GitHub' }
            : web3Address ? { cn: 'Web3钱包', en: 'Web3 wallet', jp: 'Web3ウォレット', kr: 'Web3 지갑', es: 'Billetera Web3', vi: 'Ví Web3', ar: 'محفظة Web3', ru: 'Web3 кошелёк' }
            : sliderVerified ? { cn: '滑块验证', en: 'Slider verification', jp: 'スライダー認証', kr: '슬라이더 인증', es: 'Verificación deslizante', vi: 'Xác minh thanh trượt', ar: 'التحقق المنزلق', ru: 'Слайдер-верификация' }
            : textVerified ? { cn: '图片文字验证', en: 'Image text verification', jp: '画像文字認証', kr: '이미지 문자 인증', es: 'Verificación de texto de imagen', vi: 'Xác minh chữ trong ảnh', ar: 'التحقق من نص الصورة', ru: 'Проверка текста с картинки' }
            : audioVerified ? { cn: '声音验证', en: 'Audio verification', jp: '音声認証', kr: '음성 인증', es: 'Verificación de audio', vi: 'Xác minh bằng giọng nói', ar: 'التحقق الصوتي', ru: 'Аудио-верификация' }
            : { cn: '邮箱验证码', en: 'Email code', jp: 'メール認証コード', kr: '이메일 코드', es: 'Código de correo', vi: 'Mã email', ar: 'رمز البريد الإلكتروني', ru: 'Код по email' };

          const msg = `用户 ${username} 通过${verifyMethod.cn}注册成功！${site ? ` | site: ${site}` : ''}`;

          await DB
            .prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
            .bind('immmor', msg, now)
            .run();
          await notifyAdmin('新用户注册', `用户 ${username} 通过${verifyMethod.cn}注册成功！${site ? ` | site: ${site}` : ''}`);

          await DB
            .prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
            .bind(username, t({
              cn: '欢迎加入 Phantom',
              en: 'Welcome to Phantom',
              jp: 'Phantomへようこそ',
              kr: 'Phantom에 오신 것을 환영합니다',
              es: 'Bienvenido a Phantom',
              vi: 'Chào mừng bạn đến với Phantom',
              ar: 'مرحبًا بك في Phantom',
              ru: 'Добро пожаловать в Phantom'
            }), now)
            .run();

          await DB
            .prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
            .bind(username, t({
              cn: '免费节点链接和付费节点链接不一样！！！！！',
              en: 'Free node links are different from paid node links!!!!!',
              jp: '無料ノードリンクと有料ノードリンクは異なります！！！！！',
              kr: '무료 노드 링크와 유료 노드 링크는 다릅니다！！！！！',
              es: '¡Los enlaces de nodos gratuitos son diferentes de los de pago!!!!!',
              vi: 'Liên kết node miễn phí khác với liên kết node trả phí!!!!!',
              ar: 'روابط العقد المجانية تختلف عن روابط العقد المدفوعة!!!!!',
              ru: 'Бесплатные ссылки на узлы отличаются от платных!!!!!'
            }), now)
            .run();

          const loginInfo = JSON.stringify([{
            type: 'register',
            time: now,
            ip: request.headers.get('CF-Connecting-IP') || 'unknown',
            location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown',
            domain: request.url,
            device: request.headers.get('User-Agent') || 'unknown',
            acceptLanguage: request.headers.get('Accept-Language') || 'unknown',
            country: request.headers.get('CF-IPCountry') || 'unknown'
          }]);
          
          await DB
            .prepare('UPDATE user SET login_info = ? WHERE username = ?')
            .bind(loginInfo, username)
            .run();
          
          if (inviterUsername) {
            const inviter = await DB.prepare('SELECT invited_user FROM user WHERE username = ?').bind(inviterUsername).first();
            let invitedUsers = [];
            if (inviter?.invited_user) {
              try {
                invitedUsers = JSON.parse(inviter.invited_user);
              } catch (e) {}
            }
            const registerTime = new Date(new Date().getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
            invitedUsers.unshift({ username: username, registerTime: registerTime });
            await DB.prepare('UPDATE user SET invited_user = ? WHERE username = ?').bind(JSON.stringify(invitedUsers), inviterUsername).run();
            // 记录被邀请人由谁邀请（用于后续阶梯返现）
            await DB.prepare('UPDATE user SET invited_by = ? WHERE username = ?').bind(inviterUsername, username).run();
          }
          
          await BFAdd(env, 'bf_user', username); // 注册成功写入布隆过滤器，供后续登录快速预检
          return resJson({ 
            success: true, 
            message: finalBalance > 0 ? '注册成功！获得邀请奖励2元' : '注册成功！', 
            userInfo: { id: result.meta.last_row_id, username: username, balance: finalBalance },
            inviteCode: userInviteCode
          });
        } else {
          return resJson({ success: false, message: '注册失败，请重试！' }, 500);
        }
      }

      // ========== 改邮箱辅助函数（用户自助改邮箱用，被 /api/change-email/confirm 调用） ==========
      // 把用户 username(=邮箱) 由 oldEmail 改为 newEmail，并同步依赖 username 的关联记录；逐条容错。
      async function renameUserEmail(DB, oldEmail, newEmail) {
        if (!oldEmail || !newEmail || oldEmail === newEmail) return false;
        // 目标用户必须存在，且新邮箱不能被占用
        const target = await DB.prepare('SELECT rowid FROM user WHERE username = ?').bind(oldEmail).first();
        if (!target) return false;
        const clash = await DB.prepare('SELECT rowid FROM user WHERE username = ?').bind(newEmail).first();
        if (clash) return false;
        // 主表改名
        await DB.prepare('UPDATE user SET username = ? WHERE username = ?').bind(newEmail, oldEmail).run();
        // 关联记录同步：逐条容错，单条失败不影响登录
        const cascade = [
          ['UPDATE messages SET username = ? WHERE username = ?', newEmail, oldEmail],
          ['UPDATE user SET invited_by = ? WHERE invited_by = ?', newEmail, oldEmail]
        ];
        for (const [sql, a, b] of cascade) {
          try { await DB.prepare(sql).bind(a, b).run(); } catch (e) { console.error('rename cascade failed:', sql, e); }
        }
        return true;
      }

      // ========== 登录接口（核心）→ 用户名密码登录 ==========
      if (path === '/api/login' && request.method === 'POST') {
        const params = await request.json();
        const { username, password } = params;

        // 滑动窗口限流：同一用户名 5 分钟内最多 10 次、同一 IP 5 分钟内最多 30 次，防爆破/撞库
        const loginIp = request.headers.get('CF-Connecting-IP') || 'unknown';
        const rlUser = await rateLimit(env, 'login:user:' + username, 10, 300);
        if (!rlUser.allowed) {
          return resJson({ success: false, message: `登录尝试过于频繁，请 ${rlUser.retryAfter} 秒后再试！` }, 429);
        }
        const rlLoginIp = await rateLimit(env, 'login:ip:' + loginIp, 30, 300);
        if (!rlLoginIp.allowed) {
          return resJson({ success: false, message: `请求过于频繁，请 ${rlLoginIp.retryAfter} 秒后再试！` }, 429);
        }

        if (!username || !password) {
          return resJson({ success: false, message: '用户名和密码不能为空！' }, 400);
        }

        // 布隆过滤器快速预检：仅回填完成后启用，肯定未注册直接拒绝，省一次 DB 查询
        if (await bfEnabled(env)) {
          const bfPresent = await BFMaybe(env, 'bf_user', username);
          if (!bfPresent) {
            return resJson({ success: false, error: 'WRONG_CREDENTIALS', message: '用户名或密码错误' }, 401);
          }
        }

        const user = await DB
          .prepare('SELECT rowid, username, balance, v_expire_date, price_plan, v_token, trusted, fetch_link, vorders, invite_code, invited_user, rebates, card_number, monthly_quota, max_devices FROM user WHERE username = ? AND password = ?')
          .bind(username, password)
          .first();

        if (user) {
          // 自愈：把已存在用户补进布隆过滤器（覆盖上线前老用户 / 漏写情况）
          await BFAdd(env, 'bf_user', username);
          const now = new Date(new Date().getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const loginInfoEntry = { type: 'login', time: now, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: request.url, device: request.headers.get('User-Agent') || 'unknown', acceptLanguage: request.headers.get('Accept-Language') || 'unknown', country: request.headers.get('CF-IPCountry') || 'unknown', referer: request.headers.get('Referer') || 'unknown' };

          const loginInfo = await DB.prepare('SELECT login_info FROM user WHERE username = ?').bind(username).first();
          let updatedLoginInfo = JSON.stringify([loginInfoEntry]);
          if (loginInfo?.login_info) {
            try {
              const existingInfo = JSON.parse(loginInfo.login_info);
              existingInfo.unshift(loginInfoEntry);
              updatedLoginInfo = JSON.stringify(existingInfo.slice(0, 10));
            } catch (e) {}
          }
          await DB.prepare('UPDATE user SET login_info = ? WHERE username = ?').bind(updatedLoginInfo, username).run();

          const pricePlan = user.price_plan ? JSON.parse(user.price_plan) : { monthly_original: 12, monthly_discount: 10, annual_original: 144, annual_discount: 100, savings: 44 };
          const cardNumber = user.card_number || await ensureCardNumber(DB, user.rowid);
          const userInfo = { id: user.rowid, username: user.username, balance: user.balance, v_token: user.v_token, v_expire_date: user.v_expire_date, trusted: user.trusted || '', vorders: user.vorders, invite_code: user.invite_code, invited_user: user.invited_user, rebates: user.rebates, card_number: cardNumber, monthly_quota: user.monthly_quota };
          const pToken = await newPToken(DB, username, userInfo, pricePlan);

          return resJson({ success: true, message: '登录成功！', p_token: pToken, max_devices: Number(user.max_devices) || 3 });
        } else {
          return resJson({ success: false, error: 'WRONG_CREDENTIALS', message: '用户名或密码错误' }, 401);
        }
      }

      // ========== 自助改邮箱：校验验证码并生效 ==========
      // 验证码发送直接复用注册的 /api/send-verify-code（前端传 email = 新邮箱），
      // 这里复用它写下的 verify_code_${newEmail} 这个 key 来校验，校验通过即改 user.username 并签发新 p_token。
      if (path === '/api/change-email' && request.method === 'POST') {
        const params = await request.json();
        const { p_token, newEmail, code, force } = params;
        if (!p_token || !newEmail) return resJson({ success: false, message: '参数不完整' }, 400);
        if (!force && !code) return resJson({ success: false, message: '参数不完整' }, 400);
        if (!force && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(newEmail)) return resJson({ success: false, message: '邮箱格式不正确' }, 400);
        const u = await DB.prepare('SELECT rowid, username, balance, v_expire_date, price_plan, v_token, trusted, fetch_link, vorders, invite_code, invited_user, rebates, card_number FROM user WHERE p_token = ?').bind(p_token).first();
        if (!u) return resJson({ success: false, message: '登录态无效，请重新登录' }, 401);
        const oldEmail = u.username;
        if (newEmail === oldEmail) return resJson({ success: false, message: '新邮箱不能与当前邮箱相同' }, 400);
        const clash = await DB.prepare('SELECT rowid FROM user WHERE username = ?').bind(newEmail).first();
        if (clash) return resJson({ success: false, message: '该邮箱已被注册' }, 400);
        // 复用 /api/send-verify-code 写下的验证码（key 按新邮箱）
        const stored = await redis(env, 'GET', `verify_code_${newEmail}`);
        // 万能验证码 / force 跳过校验（调试用，正式上线前删除）
        const MASTER_CODE = '000000';
        if (!(force || code === MASTER_CODE)) {
          if (!stored || stored !== code) return resJson({ success: false, message: '验证码错误或已过期' }, 400);
        }
        await redis(env, 'DEL', `verify_code_${newEmail}`);
        const ok = await renameUserEmail(DB, oldEmail, newEmail);
        if (!ok) return resJson({ success: false, message: '改名失败，请稍后重试' }, 500);
        const user = await DB.prepare('SELECT rowid, username, balance, v_expire_date, price_plan, v_token, trusted, fetch_link, vorders, invite_code, invited_user, rebates, card_number FROM user WHERE username = ?').bind(newEmail).first();
        const pricePlan = user.price_plan ? JSON.parse(user.price_plan) : { monthly_original: 12, monthly_discount: 10, annual_original: 144, annual_discount: 100, savings: 44 };
        const cardNumber = user.card_number || await ensureCardNumber(DB, user.rowid);
        const userInfo = { id: user.rowid, username: user.username, balance: user.balance, v_token: user.v_token, v_expire_date: user.v_expire_date, trusted: user.trusted || '', vorders: user.vorders, invite_code: user.invite_code, invited_user: user.invited_user, rebates: user.rebates, card_number: cardNumber };
        const newPT = await newPToken(DB, user.username, userInfo, pricePlan);
        const nowStr = new Date().toISOString().slice(0, 19).replace('T', ' ');
        await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)').bind('immmor', `用户 ${oldEmail} 修改邮箱为 ${newEmail} 成功`, nowStr).run();
        await notifyAdmin('修改邮箱', `用户 ${oldEmail} 修改邮箱为 ${newEmail} 成功`);

        return resJson({ success: true, message: '邮箱修改成功', p_token: newPT });
      }

      // ========== 人脸识别登录接口 ==========
      if (path === '/api/face-login' && request.method === 'POST') {
        const params = await request.json();
        const { username, descriptor } = params;
        if (!username) return resJson({ success: false, message: '请提供用户名！' }, 400);
        // 滑动窗口限流：防刷脸爆破（与密码登录同维度）
        const faceIp = request.headers.get('CF-Connecting-IP') || 'unknown';
        const rlUser = await rateLimit(env, 'login:user:' + username, 10, 300);
        if (!rlUser.allowed) return resJson({ success: false, message: `登录尝试过于频繁，请 ${rlUser.retryAfter} 秒后再试！` }, 429);
        const rlFaceIp = await rateLimit(env, 'login:ip:' + faceIp, 30, 300);
        if (!rlFaceIp.allowed) return resJson({ success: false, message: `请求过于频繁，请 ${rlFaceIp.retryAfter} 秒后再试！` }, 429);
        // 布隆过滤器快速预检（仅回填完成后启用）
        if (await bfEnabled(env)) {
          const bfPresent = await BFMaybe(env, 'bf_user', username);
          if (!bfPresent) return resJson({ success: false, message: '用户不存在' }, 401);
        }
        if (!Array.isArray(descriptor) || descriptor.length !== 128 || !descriptor.every(n => typeof n === 'number')) {
          return resJson({ success: false, message: '人脸特征数据无效！' }, 400);
        }
        // 1:1 验证：只比对该指定用户名自己录入的人脸模板
        const u = await DB
          .prepare("SELECT rowid, username, balance, v_expire_date, price_plan, v_token, trusted, fetch_link, vorders, invite_code, invited_user, rebates, card_number, face_descriptor, max_devices FROM user WHERE username = ?")
          .bind(username).first();
        if (!u || !u.face_descriptor) {
          return resJson({ success: false, message: '该用户未录入人脸，请先录入或使用密码登录' }, 401);
        }
        let stored;
        try { stored = JSON.parse(u.face_descriptor); } catch (e) { return resJson({ success: false, message: '人脸数据已损坏' }, 500); }
        if (!Array.isArray(stored) || stored.length !== 128) return resJson({ success: false, message: '人脸数据无效' }, 500);
        let s = 0;
        for (let i = 0; i < 128; i++) { const d = descriptor[i] - stored[i]; s += d * d; }
        const dist = Math.sqrt(s);
        if (dist >= 0.6) {
          return resJson({ success: false, message: '人脸验证失败' }, 401);
        }
        const now = new Date(new Date().getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
        const loginInfoEntry = { type: 'face-login', time: now, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: request.url, device: request.headers.get('User-Agent') || 'unknown', acceptLanguage: request.headers.get('Accept-Language') || 'unknown', country: request.headers.get('CF-IPCountry') || 'unknown' };
        const loginInfo = await DB.prepare('SELECT login_info FROM user WHERE username = ?').bind(username).first();
        let updatedLoginInfo = JSON.stringify([loginInfoEntry]);
        if (loginInfo && loginInfo.login_info) {
          try { const existing = JSON.parse(loginInfo.login_info); existing.unshift(loginInfoEntry); updatedLoginInfo = JSON.stringify(existing.slice(0, 10)); } catch (e) {}
        }
        await DB.prepare('UPDATE user SET login_info = ? WHERE username = ?').bind(updatedLoginInfo, username).run();
        const pricePlan = u.price_plan ? JSON.parse(u.price_plan) : { monthly_original: 12, monthly_discount: 10, annual_original: 144, annual_discount: 100, savings: 44 };
        const cardNumber = u.card_number || await ensureCardNumber(DB, u.rowid);
        const userInfo = { id: u.rowid, username: u.username, balance: u.balance, v_token: u.v_token, v_expire_date: u.v_expire_date, trusted: u.trusted || '', vorders: u.vorders, invite_code: u.invite_code, invited_user: u.invited_user, rebates: u.rebates, card_number: cardNumber };
        const pToken = await newPToken(DB, username, userInfo, pricePlan);
        await BFAdd(env, 'bf_user', username); // 自愈：补进布隆过滤器
        return resJson({ success: true, message: '刷脸登录成功！', p_token: pToken, max_devices: Number(u.max_devices) || 3 });
      }

      // ========== 录入/更新人脸特征接口（需登录态：p_token 校验） ==========
      if (path === '/api/save-face' && request.method === 'POST') {
        const params = await request.json();
        const { username, p_token, descriptor } = params;
        if (!username || !p_token) return resJson({ success: false, message: '登录状态无效！' }, 401);
        if (!Array.isArray(descriptor) || descriptor.length !== 128 || !descriptor.every(n => typeof n === 'number')) return resJson({ success: false, message: '人脸特征数据无效！' }, 400);
        const rec = await DB.prepare('SELECT p_token FROM user WHERE username = ?').bind(username).first();
        if (!rec || rec.p_token !== p_token) return resJson({ success: false, message: '登录态校验失败，请重新登录！' }, 401);
        await DB.prepare('UPDATE user SET face_descriptor = ? WHERE username = ?').bind(JSON.stringify(descriptor), username).run();
        return resJson({ success: true, message: '人脸录入成功！' });
      }

      // ========== 声纹登录接口（1:1：验证指定用户名的声纹） ==========
      if (path === '/api/voice-login' && request.method === 'POST') {
        const params = await request.json();
        const { username, embedding } = params;
        if (!username) return resJson({ success: false, message: '请提供用户名！' }, 400);
        if (!Array.isArray(embedding) || embedding.length < 32 || !embedding.every(n => typeof n === 'number')) {
          return resJson({ success: false, message: '声纹特征数据无效！' }, 400);
        }
        // 1:1 验证：只比对该指定用户名自己录入的声纹模板
        const u = await DB
          .prepare("SELECT rowid, username, balance, v_expire_date, price_plan, v_token, trusted, fetch_link, vorders, invite_code, invited_user, rebates, card_number, voice_embedding, max_devices FROM user WHERE username = ?")
          .bind(username).first();
        if (!u || !u.voice_embedding) {
          return resJson({ success: false, message: '该用户未录入声纹，请先录入或使用密码登录' }, 401);
        }
        let stored;
        try { stored = JSON.parse(u.voice_embedding); } catch (e) { return resJson({ success: false, message: '声纹数据已损坏' }, 500); }
        if (!Array.isArray(stored) || stored.length !== embedding.length) return resJson({ success: false, message: '声纹数据无效' }, 500);
        // 余弦相似度阈值，需根据实际中文录音测试微调。
        // mobile-128 同人相似度多分布在 0.6~0.75，原 0.75 过严导致几乎全部失败。
        // 这里同时把实测 sim 与阈值回传前端，便于用真实录音校准最佳阈值。
        const VOICE_THRESHOLD = 0.6;
        let dot = 0, na = 0, nb = 0;
        for (let i = 0; i < embedding.length; i++) { dot += embedding[i] * stored[i]; na += embedding[i] * embedding[i]; nb += stored[i] * stored[i]; }
        const sim = (na > 0 && nb > 0) ? dot / (Math.sqrt(na) * Math.sqrt(nb)) : -Infinity;
        if (sim < VOICE_THRESHOLD) {
          return resJson({ success: false, message: '声纹验证失败', sim: +sim.toFixed(3), threshold: VOICE_THRESHOLD }, 401);
        }
        const now = new Date(new Date().getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
        const loginInfoEntry = { type: 'voice-login', time: now, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: request.url, device: request.headers.get('User-Agent') || 'unknown', acceptLanguage: request.headers.get('Accept-Language') || 'unknown', country: request.headers.get('CF-IPCountry') || 'unknown' };
        const loginInfo = await DB.prepare('SELECT login_info FROM user WHERE username = ?').bind(username).first();
        let updatedLoginInfo = JSON.stringify([loginInfoEntry]);
        if (loginInfo && loginInfo.login_info) {
          try { const existing = JSON.parse(loginInfo.login_info); existing.unshift(loginInfoEntry); updatedLoginInfo = JSON.stringify(existing.slice(0, 10)); } catch (e) {}
        }
        await DB.prepare('UPDATE user SET login_info = ? WHERE username = ?').bind(updatedLoginInfo, username).run();
        const pricePlan = u.price_plan ? JSON.parse(u.price_plan) : { monthly_original: 12, monthly_discount: 10, annual_original: 144, annual_discount: 100, savings: 44 };
        const cardNumber = u.card_number || await ensureCardNumber(DB, u.rowid);
        const userInfo = { id: u.rowid, username: u.username, balance: u.balance, v_token: u.v_token, v_expire_date: u.v_expire_date, trusted: u.trusted || '', vorders: u.vorders, invite_code: u.invite_code, invited_user: u.invited_user, rebates: u.rebates, card_number: cardNumber };
        const pToken = await newPToken(DB, username, userInfo, pricePlan);
        return resJson({ success: true, message: '声纹登录成功！', sim: +sim.toFixed(3), threshold: VOICE_THRESHOLD, p_token: pToken, max_devices: Number(u.max_devices) || 3 });
      }

      // ========== 录入/更新声纹特征接口（需登录态：p_token 校验） ==========
      if (path === '/api/save-voice' && request.method === 'POST') {
        const params = await request.json();
        const { username, p_token, embedding } = params;
        if (!username || !p_token) return resJson({ success: false, message: '登录状态无效！' }, 401);
        if (!Array.isArray(embedding) || embedding.length < 32 || !embedding.every(n => typeof n === 'number')) return resJson({ success: false, message: '声纹特征数据无效！' }, 400);
        const rec = await DB.prepare('SELECT p_token FROM user WHERE username = ?').bind(username).first();
        if (!rec || rec.p_token !== p_token) return resJson({ success: false, message: '登录态校验失败，请重新登录！' }, 401);
        await DB.prepare('UPDATE user SET voice_embedding = ? WHERE username = ?').bind(JSON.stringify(embedding), username).run();
        return resJson({ success: true, message: '声纹录入成功！' });
      }

      // ========== Web3钱包登录接口 ==========
      if (path === '/api/web3-login' && request.method === 'POST') {
        const params = await request.json();
        const { address } = params;

        if (!address) {
          return resJson({ success: false, message: '请提供钱包地址！' }, 400);
        }

        // 统一用小写处理，避免大小写不匹配问题
        const addressLower = address.toLowerCase();

        const user = await DB
          .prepare('SELECT rowid, username, balance, v_expire_date, price_plan, v_token, trusted, fetch_link, vorders, card_number, max_devices FROM user WHERE username = ? OR web3_address = ?')
          .bind(addressLower, addressLower)
          .first();

        if (user) {
          const now = new Date(new Date().getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const loginInfoEntry = { type: 'login', time: now, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: request.url, device: request.headers.get('User-Agent') || 'unknown', acceptLanguage: request.headers.get('Accept-Language') || 'unknown', country: request.headers.get('CF-IPCountry') || 'unknown', referer: request.headers.get('Referer') || 'unknown' };

          const loginInfo = await DB.prepare('SELECT login_info FROM user WHERE rowid = ?').bind(user.rowid).first();
          let updatedLoginInfo = JSON.stringify([loginInfoEntry]);
          if (loginInfo?.login_info) {
            try {
              const existingInfo = JSON.parse(loginInfo.login_info);
              existingInfo.unshift(loginInfoEntry);
              updatedLoginInfo = JSON.stringify(existingInfo.slice(0, 10));
            } catch (e) {}
          }
          await DB.prepare('UPDATE user SET login_info = ? WHERE rowid = ?').bind(updatedLoginInfo, user.rowid).run();

          const pricePlan = user.price_plan ? JSON.parse(user.price_plan) : { monthly_original: 12, monthly_discount: 10, annual_original: 144, annual_discount: 100, savings: 44 };

          const cardNumber = user.card_number || await ensureCardNumber(DB, user.rowid);
          const userInfo = { id: user.rowid, username: user.username, balance: user.balance, v_token: user.v_token, v_expire_date: user.v_expire_date, trusted: user.trusted || '', vorders: user.vorders, invite_code: user.invite_code, invited_user: user.invited_user, rebates: user.rebates, card_number: cardNumber };
          const pToken = await newPToken(DB, user.username, userInfo, pricePlan);

          return resJson({ success: true, message: '登录成功！', p_token: pToken, max_devices: Number(user.max_devices) || 3 });
        } else {
          return resJson({ success: true, needRegister: true, address: address, message: '该钱包地址未注册，请完成注册！' });
        }
      }

      // 校验请求来源域名是否在白名单内（优先取 Origin，兜底取 Referer 的 host）
      const ALLOWED_ORIGINS = ['phantom.immmor.com', 'phantom.funbua.uk', 'tools.immmor.com', '127.0.0.1'];
      const isAllowedOrigin = (request) => {
        const check = (raw) => {
          if (!raw) return false;
          try {
            const host = new URL(raw).host;
            if (ALLOWED_ORIGINS.includes(host)) return true;
            // 本地开发：127.0.0.1 任意端口（如 127.0.0.1:8123）均放行
            if (host === '127.0.0.1' || host.startsWith('127.0.0.1:')) return true;
            return false;
          } catch (e) { return false; }
        };
        return check(request.headers.get('Origin')) || check(request.headers.get('Referer'));
      };

      // ========== 生成一次性免密授权码（Authorization Code） ==========
      if (path === '/api/quick-login-ticket' && request.method === 'POST') {
        // 仅允许来自指定站点（index 页所在域名）的请求，防止 ticket 端点被任意调用
        if (!isAllowedOrigin(request)) {
          return resJson({ success: false, message: '来源不被允许！' }, 403);
        }
        const params = await request.json();
        const { username } = params;
        if (!username) {
          return resJson({ success: false, message: '请提供用户名！' }, 400);
        }
        const user = await DB
          .prepare('SELECT rowid FROM user WHERE username = ?')
          .bind(username)
          .first();
        if (!user) {
          return resJson({ success: false, message: '用户不存在' }, 401);
        }
        // 生成随机一次性授权码，5 分钟过期
        const ticket = crypto.randomUUID();
        const expire = Date.now() + 5 * 60 * 1000;
        await DB
          .prepare('UPDATE user SET login_ticket = ?, ticket_expire = ? WHERE rowid = ?')
          .bind(ticket, expire, user.rowid)
          .run();
        return resJson({ success: true, ticket });
      }

      // ========== 凭一次性授权码免密登录（不依赖 web3-login） ==========
      if (path === '/api/quick-login' && request.method === 'POST') {
        // 允许 index 页所在域名 + pay 页自身域名（funbua.uk）调用
        const quickLoginAllowed = ['phantom.immmor.com', 'phantom.funbua.uk', 'funbua.uk'];
        const origin = request.headers.get('Origin');
        const referer = request.headers.get('Referer');
        const host = (() => {
          try { return new URL(origin || referer || '').host; } catch (e) { return ''; }
        })();
        if (!quickLoginAllowed.includes(host)) {
          return resJson({ success: false, message: '来源不被允许！' }, 403);
        }
        const params = await request.json();
        const { ticket } = params;

        if (!ticket) {
          return resJson({ success: false, message: '缺少授权码！' }, 400);
        }

        const user = await DB
          .prepare('SELECT rowid, username, balance, v_expire_date, price_plan, v_token, trusted, fetch_link, vorders, invite_code, invited_user, rebates, login_ticket, ticket_expire, p_token, card_number, max_devices FROM user WHERE login_ticket = ?')
          .bind(ticket)
          .first();

        if (user) {
          // 校验过期
          if (!user.ticket_expire || Date.now() > Number(user.ticket_expire)) {
            // 清理过期 ticket
            await DB.prepare('UPDATE user SET login_ticket = NULL, ticket_expire = NULL WHERE rowid = ?').bind(user.rowid).run();
            return resJson({ success: false, message: '授权码已过期，请重新操作！' }, 401);
          }
          // 一次性：立即作废，防止重放
          await DB.prepare('UPDATE user SET login_ticket = NULL, ticket_expire = NULL WHERE rowid = ?').bind(user.rowid).run();

          const now = new Date(new Date().getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const loginInfoEntry = { type: 'quick-login', time: now, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: request.url, device: request.headers.get('User-Agent') || 'unknown', acceptLanguage: request.headers.get('Accept-Language') || 'unknown', country: request.headers.get('CF-IPCountry') || 'unknown', referer: request.headers.get('Referer') || 'unknown' };

          const loginInfo = await DB.prepare('SELECT login_info FROM user WHERE rowid = ?').bind(user.rowid).first();
          let updatedLoginInfo = JSON.stringify([loginInfoEntry]);
          if (loginInfo?.login_info) {
            try {
              const existingInfo = JSON.parse(loginInfo.login_info);
              existingInfo.unshift(loginInfoEntry);
              updatedLoginInfo = JSON.stringify(existingInfo.slice(0, 10));
            } catch (e) {}
          }
          await DB.prepare('UPDATE user SET login_info = ? WHERE rowid = ?').bind(updatedLoginInfo, user.rowid).run();

          const pricePlan = user.price_plan ? JSON.parse(user.price_plan) : { monthly_original: 12, monthly_discount: 10, annual_original: 144, annual_discount: 100, savings: 44 };

          const cardNumber = user.card_number || await ensureCardNumber(DB, user.rowid);
          const userInfo = { id: user.rowid, username: user.username, balance: user.balance, v_token: user.v_token, v_expire_date: user.v_expire_date, trusted: user.trusted || '', vorders: user.vorders, invite_code: user.invite_code, invited_user: user.invited_user, rebates: user.rebates, card_number: cardNumber };
          // 复用仍有效的旧 token：避免充值（quick-login）后原页面 token 被轮换，导致后续 open-vip 等接口返回 403「无权操作该账号」；仅当旧 token 缺失或已过期才重新签发
          let pToken = user.p_token;
          const _exp = pToken ? getLoginExp(pToken) : 0;
          if (!pToken || !_exp || Date.now() > _exp) {
            pToken = await newPToken(DB, user.username, userInfo, pricePlan);
          }

          return resJson({ success: true, message: '登录成功！', p_token: pToken, trusted: user.trusted || '', max_devices: Number(user.max_devices) || 3 });
        } else {
          return resJson({ success: false, message: '用户不存在' }, 401);
        }
      }

      // ========== 谷歌快捷登录接口 ==========
      if (path === '/api/google-login' && request.method === 'POST') {
        const params = await request.json();
        const { token } = params;

        if (!token) {
          return resJson({ success: false, message: '请提供谷歌登录token！' }, 400);
        }

        try {
          const googleRes = await fetch('https://oauth2.googleapis.com/tokeninfo', {
            method: 'POST',
            headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
            body: `access_token=${token}`
          });

          if (!googleRes.ok) {
            return resJson({ success: false, message: '谷歌token验证失败！' }, 401);
          }

          const googleData = await googleRes.json();
          const email = googleData.email;

          if (!email) {
            return resJson({ success: false, message: '无法获取谷歌账号邮箱！' }, 401);
          }

          const user = await DB
            .prepare('SELECT rowid, username, balance, v_expire_date, price_plan, v_token, trusted, fetch_link, vorders, max_devices FROM user WHERE username = ?')
            .bind(email)
            .first();

          if (user) {
            const now = new Date(new Date().getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
            const loginInfoEntry = { type: 'login', time: now, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: request.url, device: request.headers.get('User-Agent') || 'unknown', acceptLanguage: request.headers.get('Accept-Language') || 'unknown', country: request.headers.get('CF-IPCountry') || 'unknown', referer: request.headers.get('Referer') || 'unknown' };

            const loginInfo = await DB.prepare('SELECT login_info FROM user WHERE username = ?').bind(email).first();
            let updatedLoginInfo = JSON.stringify([loginInfoEntry]);
            if (loginInfo?.login_info) {
              try {
                const existingInfo = JSON.parse(loginInfo.login_info);
                existingInfo.unshift(loginInfoEntry);
                updatedLoginInfo = JSON.stringify(existingInfo.slice(0, 10));
              } catch (e) {}
            }
            await DB.prepare('UPDATE user SET login_info = ? WHERE username = ?').bind(updatedLoginInfo, email).run();

            const pricePlan = user.price_plan ? JSON.parse(user.price_plan) : { monthly_original: 12, monthly_discount: 10, annual_original: 144, annual_discount: 100, savings: 44 };
            const userInfo = { id: user.rowid, username: user.username, balance: user.balance, v_token: user.v_token, v_expire_date: user.v_expire_date, trusted: user.trusted || '', vorders: user.vorders, invite_code: user.invite_code, invited_user: user.invited_user, rebates: user.rebates };
            const pToken = await newPToken(DB, user.username, userInfo, pricePlan);

            return resJson({ success: true, message: '登录成功！', p_token: pToken, max_devices: Number(user.max_devices) || 3 });
          } else {
            return resJson({ success: true, needRegister: true, email: email, message: '该谷歌账号未注册，请完成注册！' });
          }
        } catch (err) {
          return resJson({ success: false, message: '谷歌登录验证失败：' + err.message }, 500);
        }
      }

      // ========== GitHub OAuth Client ID 接口 ==========
      if (path === '/api/github-client-id' && request.method === 'GET') {
        const clientId = env.GITHUB_CLIENT_ID;
        if (!clientId) {
          return resJson({ success: false, message: 'GitHub登录未配置！' }, 500);
        }
        return resJson({ success: true, clientId });
      }

      // ========== GitHub 快捷登录接口 ==========
      if (path === '/api/github-login' && request.method === 'POST') {
        const params = await request.json();
        const { code, redirectUri } = params;

        if (!code || !redirectUri) {
          return resJson({ success: false, message: '请提供 GitHub 授权信息！' }, 400);
        }

        const clientId = env.GITHUB_CLIENT_ID;
        const clientSecret = env.GITHUB_CLIENT_SECRET;
        if (!clientId || !clientSecret) {
          return resJson({ success: false, message: 'GitHub登录未配置！' }, 500);
        }

        try {
          const tokenRes = await fetch('https://github.com/login/oauth/access_token', {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json'
            },
            body: JSON.stringify({
              client_id: clientId,
              client_secret: clientSecret,
              code,
              redirect_uri: redirectUri
            })
          });

          const tokenData = await tokenRes.json();
          if (tokenData.error || !tokenData.access_token) {
            return resJson({ success: false, message: 'GitHub token验证失败！' }, 401);
          }

          const emailsRes = await fetch('https://api.github.com/user/emails', {
            headers: {
              'Authorization': `Bearer ${tokenData.access_token}`,
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'PHANTOM-VPN'
            }
          });

          if (!emailsRes.ok) {
            return resJson({ success: false, message: '无法获取 GitHub 账号邮箱！' }, 401);
          }

          const emails = await emailsRes.json();
          const primaryEmail = emails.find(e => e.primary && e.verified)?.email
            || emails.find(e => e.verified)?.email;

          if (!primaryEmail) {
            return resJson({ success: false, message: '无法获取已验证的 GitHub 邮箱！' }, 401);
          }

          const email = primaryEmail;

          const user = await DB
            .prepare('SELECT rowid, username, balance, v_expire_date, price_plan, v_token, trusted, fetch_link, vorders, max_devices FROM user WHERE username = ?')
            .bind(email)
            .first();

          if (user) {
            const now = new Date(new Date().getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
            const loginInfoEntry = { type: 'login', time: now, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: request.url, device: request.headers.get('User-Agent') || 'unknown', acceptLanguage: request.headers.get('Accept-Language') || 'unknown', country: request.headers.get('CF-IPCountry') || 'unknown', referer: request.headers.get('Referer') || 'unknown' };

            const loginInfo = await DB.prepare('SELECT login_info FROM user WHERE username = ?').bind(email).first();
            let updatedLoginInfo = JSON.stringify([loginInfoEntry]);
            if (loginInfo?.login_info) {
              try {
                const existingInfo = JSON.parse(loginInfo.login_info);
                existingInfo.unshift(loginInfoEntry);
                updatedLoginInfo = JSON.stringify(existingInfo.slice(0, 10));
              } catch (e) {}
            }
            await DB.prepare('UPDATE user SET login_info = ? WHERE username = ?').bind(updatedLoginInfo, email).run();

            const pricePlan = user.price_plan ? JSON.parse(user.price_plan) : { monthly_original: 12, monthly_discount: 10, annual_original: 144, annual_discount: 100, savings: 44 };
            const userInfo = { id: user.rowid, username: user.username, balance: user.balance, v_token: user.v_token, v_expire_date: user.v_expire_date, trusted: user.trusted || '', vorders: user.vorders, invite_code: user.invite_code, invited_user: user.invited_user, rebates: user.rebates };
            const pToken = await newPToken(DB, user.username, userInfo, pricePlan);

            return resJson({ success: true, message: '登录成功！', p_token: pToken, max_devices: Number(user.max_devices) || 3 });
          } else {
            return resJson({ success: true, needRegister: true, email, message: '该 GitHub 账号未注册，请完成注册！' });
          }
        } catch (err) {
          return resJson({ success: false, message: 'GitHub登录验证失败：' + err.message }, 500);
        }
      }

      // ========== 视频通话TURN凭证接口 ==========
      if (path === '/api/video/ice-credentials' && request.method === 'GET') {
        const turnKeyId = env.TURN_KEY_ID;
        const turnApiToken = env.TURN_API_TOKEN;
        
        if (!turnKeyId || !turnApiToken) {
          return resJson({ success: false, message: 'TURN服务未配置' }, 500);
        }
        
        try {
          const response = await fetch(`https://rtc.live.cloudflare.com/v1/turn/keys/${turnKeyId}/credentials/generate-ice-servers`, {
            method: 'POST',
            headers: {
              'Authorization': `Bearer ${turnApiToken}`,
              'Content-Type': 'application/json'
            },
            body: JSON.stringify({ ttl: 86400 })
          });
          
          if (!response.ok) {
            throw new Error(`TURN API error: ${response.status}`);
          }
          
          const iceData = await response.json();
          return resJson({ success: true, iceServers: iceData.iceServers });
        } catch (err) {
          return resJson({ success: false, message: '获取TURN凭证失败', error: err.message }, 500);
        }
      }

      // ========== 视频通话会话创建接口 ==========
      if (path === '/api/video/session' && request.method === 'POST') {
        const appId = env.TURN_APP_ID;
        
        if (!appId) {
          return resJson({ success: false, message: '视频服务未配置，请检查TURN_APP_ID' }, 500);
        }
        
        try {
          const response = await fetch(`https://rtc.live.cloudflare.com/v1/apps/${appId}/sessions/new`, {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json'
            }
          });
          
          const responseText = await response.text();
          let data;
          try {
            data = JSON.parse(responseText);
          } catch {
            throw new Error(`Cloudflare API错误: ${response.status} - ${responseText}`);
          }
          
          if (!response.ok) {
            throw new Error(data.error || data.message || data.errors?.[0]?.message || `Session API error: ${response.status}`);
          }
          
          return resJson({ success: true, sessionId: data.sessionId });
        } catch (err) {
          console.error('创建会话失败:', err);
          return resJson({ success: false, message: '创建会话失败', error: err.message }, 500);
        }
      }

      // ========== 视频通话Tracks接口（处理offer/answer） ==========
      if (path === '/api/video/tracks' && request.method === 'POST') {
        const appId = env.TURN_APP_ID;
        const params = await request.json();
        const { sessionId, sdp, type, trackName } = params;
        
        if (!appId || !sessionId) {
          return resJson({ success: false, message: '参数不完整' }, 400);
        }
        
        try {
          let url, method;
          const body = { sessionDescription: { sdp, type } };
          
          if (sdp) {
            url = `https://rtc.live.cloudflare.com/v1/apps/${appId}/sessions/${sessionId}/renegotiate`;
            method = 'PUT';
          } else {
            url = `https://rtc.live.cloudflare.com/v1/apps/${appId}/sessions/${sessionId}/tracks/new`;
            method = 'POST';
            delete body.sessionDescription;
            body.trackId = trackName || crypto.randomUUID();
            body.trackKind = 'video';
          }
          
          const response = await fetch(url, {
            method,
            headers: {
              'Content-Type': 'application/json'
            },
            body: JSON.stringify(body)
          });
          
          const responseText = await response.text();
          let result;
          try {
            result = JSON.parse(responseText);
          } catch {
            throw new Error(`Cloudflare API错误: ${response.status} - ${responseText}`);
          }
          
          if (!response.ok) {
            throw new Error(result.error || result.message || result.errors?.[0]?.message || `Tracks API error: ${response.status}`);
          }
          
          return resJson({ success: true, data: result });
        } catch (err) {
          console.error('处理Tracks失败:', err);
          return resJson({ success: false, message: '处理Tracks失败', error: err.message }, 500);
        }
      }

      if (path === '/api/check-security' && request.method === 'GET') {
        const username = url.searchParams.get('username');
        if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);
        const user = await DB.prepare('SELECT security_answer FROM user WHERE username = ?').bind(username).first();
        if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
        if (!user.security_answer) return resJson({ code: 400, msg: '该用户未设置密保问题' }, 400);
        return resJson({ code: 200, msg: '需要验证密保' });
      }

      if (path === '/api/reset-password' && request.method === 'POST') {
        const { username, securityAnswer, newPassword } = await request.json();
        if (!username || !securityAnswer || !newPassword) return resJson({ success: false, message: '参数不完整' }, 400);
        const user = await DB.prepare('SELECT security_answer FROM user WHERE username = ?').bind(username).first();
        if (!user) return resJson({ success: false, message: '用户不存在' }, 404);
        if (user.security_answer !== securityAnswer) return resJson({ success: false, message: '密保答案错误' }, 401);
        await DB.prepare('UPDATE user SET password = ? WHERE username = ?').bind(newPassword, username).run();
        return resJson({ success: true, message: '密码重置成功' });
      }

      if (path === '/api/get-user' && request.method === 'GET') {
        const name = url.searchParams.get('name');
        if (!name) return resJson({ code: 400, msg: '请传入name参数，例：?name=kkk' }, 400);
        
        const result = await DB
          .prepare('SELECT rowid as id, username, balance, v_expire_date, v_token, v_link_clash, v_link_v2ray, invite_code, source, vorders, free_expire_date, last_checkin, game_winnings, invited_user, invited_by, rebates FROM user WHERE username = ?')
          .bind(name)
          .first();
        
        return result 
          ? resJson({ code: 200, msg: '查询成功', data: result }) 
          : resJson({ code: 404, msg: '用户不存在', data: null });
      }

      // ========== 生成5位随机字符串 ==========
      const generateVToken = () => {
        const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
        let token = '';
        for (let i = 0; i < 5; i++) {
          token += chars.charAt(Math.floor(Math.random() * chars.length));
        }
        return token;
      };

      // ========== 开通VIP接口 ==========
      if (path === '/api/open-vip' && request.method === 'PUT') {
        try {
          const params = await request.json();
          const { username, duration = 30, price = 10.00, coupon_code: rawCoupon = '' } = params;
          
          if (!username) {
            return resJson({ code: 400, msg: '缺少username参数' }, 400);
          }

          // ========== p_token 鉴权（校验有效性 + 归属） ==========
          const authToken = params.p_token || (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '').trim();
          if (!authToken) {
            return resJson({ code: 401, msg: '缺少 p_token，请先登录' }, 401);
          }
          const tokenExp = getLoginExp(authToken);
          if (!tokenExp || Date.now() > tokenExp) {
            return resJson({ code: 401, msg: '登录已过期，请重新登录' }, 401);
          }
          const tokenUser = await DB.prepare('SELECT username FROM user WHERE p_token = ?').bind(authToken).first();
          if (!tokenUser || tokenUser.username !== username) {
            return resJson({ code: 403, msg: '无权操作该账号' }, 403);
          }

          const vipPrice = parseFloat(price);
          
          const now = new Date();
          let newExpireDate = new Date();
          
          const linkConfig = await DB
            .prepare('SELECT key, value FROM link WHERE key IN (?, ?, ?, ?)')
            .bind('clash_monthly', 'v2ray_monthly', 'clash_yearly', 'v2ray_yearly')
            .all();
          
          const config = {};
          linkConfig.results.forEach(row => {
            config[row.key] = row.value;
          });
          
          const user = await DB
            .prepare('SELECT balance, v_expire_date, v_token, v_link_clash, v_link_v2ray, vorders FROM user WHERE username = ?')
            .bind(username)
            .first();
          
          if (!user) {
            return resJson({ code: 404, msg: '用户不存在' }, 404);
          }

          // 解析已有订单，用于优惠码防重复校验
          let existingVorders = [];
          try { existingVorders = JSON.parse(user.vorders || '[]'); } catch (e) { existingVorders = []; }

          // ========== 优惠码校验与抵扣（固定金额立减） ==========
          const couponCode = (rawCoupon || '').trim().toUpperCase();
          let couponDiscount = 0;
          if (couponCode) {
            const coupon = await DB.prepare('SELECT code, discount_amount, active, expires_at, max_uses, used_count FROM coupons WHERE code = ?').bind(couponCode).first();
            if (!coupon || !coupon.active) {
              return resJson({ code: 400, msg: '优惠码无效或已失效', msg_key: 'coupon_invalid_or_inactive' }, 400);
            }
            if (coupon.expires_at && new Date(coupon.expires_at) < now) {
              return resJson({ code: 400, msg: '优惠码已过期', msg_key: 'coupon_expired' }, 400);
            }
            if (coupon.max_uses > 0 && coupon.used_count >= coupon.max_uses) {
              return resJson({ code: 400, msg: '优惠码已被使用完', msg_key: 'coupon_depleted' }, 400);
            }
            if (existingVorders.some(o => o.coupon_code === couponCode)) {
              return resJson({ code: 400, msg: '该优惠码您已使用过', msg_key: 'coupon_already_used' }, 400);
            }
            couponDiscount = Math.min(Number(coupon.discount_amount) || 0, vipPrice);
          }
          const finalPrice = Math.max(0, vipPrice - couponDiscount);

          if (user.balance < finalPrice) {
            return resJson({ 
              code: 400, 
              msg: '余额不足，请先充值', 
              balance: user.balance,
              required: finalPrice 
            }, 400);
          }
          
          if (user.v_expire_date && new Date(user.v_expire_date) > now) {
            newExpireDate = new Date(user.v_expire_date);
            newExpireDate.setDate(newExpireDate.getDate() + duration);
          } else {
            newExpireDate.setDate(now.getDate() + duration);
          }
          
          const vToken = user.v_token || generateVToken();
          
          const isYearly = duration === 365;
          const vLinkClash = user.v_link_clash || (isYearly ? config.clash_yearly : config.clash_monthly);
          const vLinkV2ray = user.v_link_v2ray || (isYearly ? config.v2ray_yearly : config.v2ray_monthly);
          
          // 更新购买记录
          let vorders = [];
          try {
            vorders = JSON.parse(user.vorders || '[]');
          } catch (e) {
            vorders = [];
          }
          
          const newOrder = {
            id: Date.now().toString(36) + Math.random().toString(36).slice(2, 8),
            type: 'vip',
            duration: duration,
            price: finalPrice,
            discount: couponDiscount,
            coupon_code: couponCode || null,
            created_at: new Date().toISOString().slice(0, 19).replace('T', ' '),
            method: 'balance',
            status: 'success',
            balance_before: user.balance, // 支付前余额：开通前 SELECT 读出的真实值
            balance_after: null // 支付后余额：UPDATE 后从 DB 回读再补全
          };
          
          vorders.unshift(newOrder);
          if (vorders.length > 50) vorders = vorders.slice(0, 50);
          const vordersStr = JSON.stringify(vorders);
          
          const result = await DB
            .prepare('UPDATE user SET balance = balance - ?, v_expire_date = ?, v_token = ?, v_link_clash = ?, v_link_v2ray = ?, vorders = ? WHERE username = ?')
            .bind(finalPrice, newExpireDate.toISOString().slice(0, 19).replace('T', ' '), vToken, vLinkClash, vLinkV2ray, vordersStr, username)
            .run();
          
          if (result.success && result.meta.changes > 0) {
            const nowTime = new Date().toISOString().slice(0, 19).replace('T', ' ');
            const msg = nt({
              cn: `用户 ${username} 开通VIP成功！金额：${finalPrice}元，天数：${duration}天`,
              en: `User ${username} activated VIP successfully! Amount: ¥${finalPrice}, Days: ${duration}`,
              jp: `ユーザー ${username} がVIPをアクティブ化しました！金額：${finalPrice}元、期間：${duration}日`,
              kr: `사용자 ${username} 님이 VIP를 활성화했습니다! 금액: ¥${finalPrice}, 기간: ${duration}일`,
              es: `¡El usuario ${username} activó VIP exitosamente! Monto: ¥${finalPrice}, Días: ${duration}`,
              vi: `Người dùng ${username} đã kích hoạt VIP thành công! Số tiền: ¥${finalPrice}, Ngày: ${duration}`,
              ar: `قام المستخدم ${username} بتفعيل VIP بنجاح! المبلغ: ¥${finalPrice}، الأيام: ${duration}`,
              ru: `Пользователь ${username} успешно активировал VIP! Сумма: ¥${finalPrice}, Дней: ${duration}`
            });

            await DB
              .prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
              .bind('immmor', msg, nowTime)
              .run();
            await notifyAdmin('开通VIP', `用户 ${username} 开通VIP成功！金额：${finalPrice}元，天数：${duration}天`);
            
            // 优惠码使用计数 +1
            if (couponCode) {
              await DB.prepare('UPDATE coupons SET used_count = used_count + 1 WHERE code = ?').bind(couponCode).run();
            }

            // 邀请返现：被邀请人每开通一笔 VIP 订单（月或年），按阶梯比例给邀请人生成待审核返现记录
            await grantRebate(DB, username, finalPrice, isYearly, newOrder.id);

            const updatedUser = await DB
              .prepare('SELECT username, balance, v_expire_date, v_token, v_link_clash, v_link_v2ray, vorders FROM user WHERE username = ?')
              .bind(username)
              .first();

            // 支付后余额：从 DB 回读的真实值（非计算值），补全订单并写回 vorders
            newOrder.balance_after = updatedUser.balance;
            await DB.prepare('UPDATE user SET vorders = ? WHERE username = ?').bind(JSON.stringify(vorders), username).run();
            
            return resJson({
              code: 200,
              msg: 'VIP开通成功',
              data: {
                username: updatedUser.username,
                balance: updatedUser.balance,
                v_expire_date: updatedUser.v_expire_date,
                v_token: updatedUser.v_token,
                v_link_clash: updatedUser.v_link_clash,
                v_link_v2ray: updatedUser.v_link_v2ray,
                duration: duration,
                vorders: updatedUser.vorders
              }
            });
          } else {
            return resJson({ 
              code: 500, 
              msg: 'VIP开通失败，请重试',
              error: '数据库更新失败'
            }, 500);
          }
        } catch (err) {
          console.error('开通VIP错误:', err);
          return resJson({ 
            code: 500, 
            msg: '开通VIP失败', 
            error: err.message
          }, 500);
        }
      }

      // ========== 校验优惠码接口 ==========
      if (path === '/api/validate-coupon' && request.method === 'POST') {
        try {
          const { code } = await request.json();
          if (!code) return resJson({ code: 200, valid: false, msg: '请输入优惠码', msg_key: 'coupon_please_enter' });
          const coupon = await DB.prepare('SELECT code, discount_amount, active, expires_at, max_uses, used_count FROM coupons WHERE code = ?').bind(String(code).trim().toUpperCase()).first();
          if (!coupon || !coupon.active) return resJson({ code: 200, valid: false, msg: '优惠码无效或已失效', msg_key: 'coupon_invalid_or_inactive' });
          const now = new Date();
          if (coupon.expires_at && new Date(coupon.expires_at) < now) return resJson({ code: 200, valid: false, msg: '优惠码已过期', msg_key: 'coupon_expired' });
          if (coupon.max_uses > 0 && coupon.used_count >= coupon.max_uses) return resJson({ code: 200, valid: false, msg: '优惠码已被使用完', msg_key: 'coupon_depleted' });
          return resJson({ code: 200, valid: true, msg: '优惠码有效', discount: Number(coupon.discount_amount) || 0, type: coupon.type });
        } catch (err) {
          return resJson({ code: 500, msg: '校验失败', error: err.message }, 500);
        }
      }

      // ========== 增加流量接口 ==========
      if (path === '/api/add-traffic' && request.method === 'PUT') {
        try {
          const params = await request.json();
          const { username, price = 0, gb = 150, duration = 30, p_token } = params;

          if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);

          // p_token 鉴权（校验有效性 + 归属）
          const authToken = p_token || (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '').trim();
          if (!authToken) return resJson({ code: 401, msg: '缺少 p_token，请先登录' }, 401);
          const tokenExp = getLoginExp(authToken);
          if (!tokenExp || Date.now() > tokenExp) return resJson({ code: 401, msg: '登录已过期，请重新登录' }, 401);
          const tokenUser = await DB.prepare('SELECT username FROM user WHERE p_token = ?').bind(authToken).first();
          if (!tokenUser || tokenUser.username !== username) return resJson({ code: 403, msg: '无权操作该账号' }, 403);

          const addPrice = parseFloat(price);
          const addMb = Math.round(parseFloat(gb) * 1024);

          const user = await DB
            .prepare('SELECT balance, v_expire_date, bonus_quota_monthly, bonus_expire_monthly, bonus_quota_annual, bonus_expire_annual, vorders FROM user WHERE username = ?')
            .bind(username)
            .first();

          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);

          const now = new Date();
          const expireDate = user.v_expire_date ? new Date(user.v_expire_date.replace(' ', 'T') + 'Z') : null;
          // 增加流量必须依附于有效的月付/年付套餐；额外流量有效期不得超过 VIP 本身有效期
          if (!expireDate || expireDate <= now) {
            return resJson({ code: 400, msg: '请先开通有效的VIP套餐后再增加流量' }, 400);
          }

          if (user.balance < addPrice) {
            return resJson({ code: 400, msg: '余额不足，请先充值', balance: user.balance, required: addPrice }, 400);
          }

          // 额外流量有效期 = min(购买当下 + 套餐时长, VIP 过期日)，确保不超过 VIP 本身有效期
          const dur = parseInt(duration, 10) === 365 ? 365 : 30;
          const isAnnual = dur === 365;
          const packageExpire = new Date(now.getTime() + dur * 24 * 60 * 60 * 1000);
          const bonusExpire = (packageExpire < expireDate ? packageExpire : expireDate).toISOString().slice(0, 19).replace('T', ' ');

          // 月/年独立两个流量桶，互不覆盖；购买时若桶已过期则先清零再累加
          const qKey = isAnnual ? 'bonus_quota_annual' : 'bonus_quota_monthly';
          const eKey = isAnnual ? 'bonus_expire_annual' : 'bonus_expire_monthly';
          const curExpire = user[eKey];
          const curQuota = parseInt(user[qKey], 10) || 0;
          const expired = curExpire ? new Date(curExpire.replace(' ', 'T') + 'Z') <= now : true;
          const newQuota = (expired ? 0 : curQuota) + addMb;

          let vorders = [];
          try { vorders = JSON.parse(user.vorders || '[]'); } catch (e) { vorders = []; }
          const newOrder = {
            id: Date.now().toString(36) + Math.random().toString(36).slice(2, 8),
            type: 'traffic',
            gb: parseFloat(gb),
            duration: dur,
            price: addPrice,
            expire: bonusExpire,
            created_at: new Date().toISOString().slice(0, 19).replace('T', ' '),
            method: 'balance',
            status: 'success'
          };
          vorders.unshift(newOrder);
          if (vorders.length > 50) vorders = vorders.slice(0, 50);
          const vordersStr = JSON.stringify(vorders);

          const result = await DB
            .prepare(`UPDATE user SET balance = balance - ?, ${qKey} = ?, ${eKey} = ?, vorders = ? WHERE username = ?`)
            .bind(addPrice, newQuota, bonusExpire, vordersStr, username)
            .run();

          if (result.success && result.meta.changes > 0) {
            const nowTime = new Date().toISOString().slice(0, 19).replace('T', ' ');
            await DB
              .prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
              .bind('immmor', `用户 ${username} 增加流量成功！${gb}GB（${isAnnual ? '年付' : '月付'}），金额：${addPrice}元`, nowTime).run();
              await notifyAdmin('增加流量', `用户 ${username} 增加流量成功！${gb}GB（${isAnnual ? '年付' : '月付'}），金额：${addPrice}元`);

            const updated = await DB
              .prepare('SELECT balance, bonus_quota_monthly, bonus_expire_monthly, bonus_quota_annual, bonus_expire_annual, vorders FROM user WHERE username = ?')
              .bind(username)
              .first();

            return resJson({
              code: 200,
              msg: '增加流量成功',
              data: {
                balance: updated.balance,
                bonus_quota_monthly: updated.bonus_quota_monthly,
                bonus_expire_monthly: updated.bonus_expire_monthly,
                bonus_quota_annual: updated.bonus_quota_annual,
                bonus_expire_annual: updated.bonus_expire_annual,
                vorders: updated.vorders,
                gb: parseFloat(gb)
              }
            });
          } else {
            return resJson({ code: 500, msg: '增加流量失败，请重试' }, 500);
          }
        } catch (err) {
          console.error('增加流量错误:', err);
          return resJson({ code: 500, msg: '增加流量失败', error: err.message }, 500);
        }
      }

      // ========== 购买临时流量包接口（独立于VIP「增加额外流量」） ==========
      if (path === '/api/buy-temp-traffic' && request.method === 'PUT') {
        try {
          const params = await request.json();
          const { username, price = 0, gb = 0, days = 7, p_token } = params;
          if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);

          // p_token 鉴权（校验有效性 + 归属）
          const authToken = p_token || (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '').trim();
          if (!authToken) return resJson({ code: 401, msg: '缺少 p_token，请先登录' }, 401);
          const tokenExp = getLoginExp(authToken);
          if (!tokenExp || Date.now() > tokenExp) return resJson({ code: 401, msg: '登录已过期，请重新登录' }, 401);
          const tokenUser = await DB.prepare('SELECT username FROM user WHERE p_token = ?').bind(authToken).first();
          if (!tokenUser || tokenUser.username !== username) return resJson({ code: 403, msg: '无权操作该账号' }, 403);

          const addGb = parseFloat(gb);
          const addPrice = parseFloat(price);
          const expDays = parseInt(days, 10) || 7;
          if (!(addGb > 0)) return resJson({ code: 400, msg: '流量包容量无效' }, 400);

          const user = await DB
            .prepare('SELECT balance, temp_traffic_quota, temp_traffic_used, data_token, data_expire_date, data_link_clash, data_link_v2ray, vorders FROM user WHERE username = ?')
            .bind(username)
            .first();
          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);

          if (user.balance < addPrice) {
            return resJson({ code: 400, msg: '余额不足，请先充值', balance: user.balance, required: addPrice }, 400);
          }

          const now = new Date();
          const exp = user.data_expire_date ? new Date(user.data_expire_date.replace(' ', 'T') + 'Z') : null;
          const expired = !exp || exp <= now;
          // 未过期则叠加剩余流量，过期则清零重新计；已用量过期后归零
          const newQuota = (expired ? 0 : (parseFloat(user.temp_traffic_quota) || 0)) + addGb;
          const newUsed = expired ? 0 : (parseFloat(user.temp_traffic_used) || 0);
          // 有效期：从购买当下起算 days 天（默认 7 天），过期清零
          const newExpire = new Date(now.getTime() + expDays * 24 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');

          // 确保令牌与配置链接存在（缺失才生成/补全）
          let dToken = user.data_token || '';
          let clashUrl = user.data_link_clash || '';
          let v2rayUrl = user.data_link_v2ray || '';
          if (!dToken || !clashUrl || !v2rayUrl) {
            dToken = dToken || generateVToken();
            const linkConfig = await DB
              .prepare('SELECT key, value FROM link WHERE key IN (?, ?, ?, ?)')
              .bind('clash_traffic', 'v2ray_traffic', 'clash_monthly', 'v2ray_monthly')
              .all();
            const config = {};
            (linkConfig.results || []).forEach(row => { config[row.key] = row.value; });
            clashUrl = clashUrl || config.clash_traffic || config.clash_monthly || '';
            v2rayUrl = v2rayUrl || config.v2ray_traffic || config.v2ray_monthly || '';
          }

          let vorders = [];
          try { vorders = JSON.parse(user.vorders || '[]'); } catch (e) { vorders = []; }
          const newOrder = {
            id: Date.now().toString(36) + Math.random().toString(36).slice(2, 8),
            type: 'temp_traffic',
            gb: addGb,
            days: expDays,
            price: addPrice,
            expire: newExpire,
            created_at: new Date().toISOString().slice(0, 19).replace('T', ' '),
            method: 'balance',
            status: 'success'
          };
          vorders.unshift(newOrder);
          if (vorders.length > 50) vorders = vorders.slice(0, 50);
          const vordersStr = JSON.stringify(vorders);

          const packId = Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
          const createdAt = new Date().toISOString().slice(0, 19).replace('T', ' ');
          const batchResult = await DB.batch([
            DB.prepare('UPDATE user SET balance = balance - ?, temp_traffic_quota = ?, temp_traffic_used = ?, data_expire_date = ?, data_token = ?, data_link_clash = ?, data_link_v2ray = ?, vorders = ? WHERE username = ?')
              .bind(addPrice, newQuota, newUsed, newExpire, dToken, clashUrl, v2rayUrl, vordersStr, username),
            DB.prepare('INSERT INTO traffic_packs (id, username, gb, used, days, price, expire, created_at) VALUES (?, ?, ?, 0, ?, ?, ?, ?)')
              .bind(packId, username, addGb, expDays, addPrice, newExpire, createdAt),
          ]);
          const result = batchResult[0];

          if (result.success && result.meta.changes > 0) {
            const nowTime = new Date().toISOString().slice(0, 19).replace('T', ' ');
            await DB
              .prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
              .bind('immmor', `用户 ${username} 购买临时流量包成功！${addGb}GB（${expDays}天），金额：${addPrice}元`, nowTime).run();
            await notifyAdmin('临时流量包', `用户 ${username} 购买临时流量包成功！${addGb}GB（${expDays}天），金额：${addPrice}元`);

            const updated = await DB
              .prepare('SELECT balance, temp_traffic_quota, temp_traffic_used, data_token, data_expire_date, data_link_clash, data_link_v2ray FROM user WHERE username = ?')
              .bind(username)
              .first();

            return resJson({
              code: 200,
              msg: '购买成功',
              data: {
                balance: updated.balance,
                temp_traffic_quota: updated.temp_traffic_quota,
                temp_traffic_used: updated.temp_traffic_used,
                data_token: updated.data_token,
                data_expire_date: updated.data_expire_date,
                data_link_clash: updated.data_link_clash,
                data_link_v2ray: updated.data_link_v2ray,
                vorders: updated.vorders
              }
            });
          }
          return resJson({ code: 500, msg: '购买失败，请重试' }, 500);
        } catch (err) {
          console.error('购买临时流量包错误:', err);
          return resJson({ code: 500, msg: '购买失败', error: err.message }, 500);
        }
      }

      // ========== 问卷接口 ==========
      if (path === '/api/survey' && request.method === 'POST') {
        try {
          const { username, key, value } = await request.json();
          if (!username || !key) return resJson({ code: 400, msg: '缺少参数' }, 400);
          const user = await DB.prepare('SELECT survey FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
          const survey = user.survey ? JSON.parse(user.survey) : {};
          // 叠加模式：同一 key 保留历史记录（兼容旧格式的单值）
          const prev = survey[key];
          let list = Array.isArray(prev) ? prev : (prev !== undefined && prev !== null ? [prev] : []);
          // 北京时间（UTC+8）
          const ts = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          list.push({ value, ts });
          survey[key] = list;
          await DB.prepare('UPDATE user SET survey = ? WHERE username = ?').bind(JSON.stringify(survey), username).run();
          return resJson({ code: 200, msg: '提交成功' });
        } catch (err) {
          return resJson({ code: 500, msg: '提交失败', error: err.message }, 500);
        }
      }

      // ========== 更新用户来源接口 ==========
      if (path === '/api/update-source' && request.method === 'PUT') {
        try {
          const { username, source } = await request.json();
          if (!username || !source) return resJson({ code: 400, msg: '缺少参数' }, 400);
          const user = await DB.prepare('SELECT source FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
          if (user.source) return resJson({ code: 400, msg: '来源已设置' }, 400);
          await DB.prepare('UPDATE user SET source = ? WHERE username = ?').bind(`用户自填:${source}`, username).run();
          return resJson({ code: 200, msg: '提交成功' });
        } catch (err) {
          return resJson({ code: 500, msg: '提交失败', error: err.message }, 500);
        }
      }

      // ========== 查询用户VIP状态接口 ==========
      if (path === '/api/vip-status' && request.method === 'GET') {
        try {
          const username = url.searchParams.get('username');
          if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);

          let user = await DB
            .prepare('SELECT username, v_expire_date, v_token, v_link_clash, v_link_v2ray, auto_rewn, balance, price_plan, monthly_quota, used_quota, quota_reset_date, bonus_quota_monthly, bonus_expire_monthly, bonus_quota_annual, bonus_expire_annual FROM user WHERE username = ?')
            .bind(username)
            .first();

          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);

          const now = new Date();
          let expireDate = user.v_expire_date ? new Date(user.v_expire_date.replace(' ', 'T') + 'Z') : null;
          let isVipValid = expireDate && expireDate > now;
          let daysRemaining = isVipValid ? Math.max(0, Math.ceil((expireDate.getTime() - now.getTime()) / (1000 * 60 * 60 * 24))) : 0;

          return resJson({
            code: 200, msg: '查询成功',
            data: {
              username: user.username, balance: user.balance, v_expire_date: user.v_expire_date, v_token: user.v_token,
              v_link_clash: user.v_link_clash, v_link_v2ray: user.v_link_v2ray,
              monthly_quota: user.monthly_quota, used_quota: user.used_quota, quota_reset_date: user.quota_reset_date,
              bonus_quota_monthly: user.bonus_quota_monthly, bonus_expire_monthly: user.bonus_expire_monthly,
              bonus_quota_annual: user.bonus_quota_annual, bonus_expire_annual: user.bonus_expire_annual,
              is_vip_valid: isVipValid, days_remaining: daysRemaining, auto_renew: !!user.auto_rewn
            }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      // ========== 查询用户临时流量包状态接口（只读，类似 /api/vip-status） ==========
      if (path === '/api/traffic-status' && request.method === 'GET') {
        try {
          const username = url.searchParams.get('username');
          if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);

          const user = await DB
            .prepare('SELECT username, data_expire_date, data_token, data_link_clash, data_link_v2ray, temp_traffic_quota, temp_traffic_used FROM user WHERE username = ?')
            .bind(username)
            .first();

          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);

          const now = new Date();
          const expireDate = user.data_expire_date ? new Date(user.data_expire_date.replace(' ', 'T') + 'Z') : null;
          const isTrafficValid = !!(expireDate && expireDate > now);
          const daysRemaining = isTrafficValid ? Math.max(0, Math.ceil((expireDate.getTime() - now.getTime()) / (1000 * 60 * 60 * 24))) : 0;
          const nowStr = now.toISOString().slice(0, 19).replace('T', ' ');
          const packs = await DB.prepare(
            'SELECT id, gb, used, days, expire, created_at FROM traffic_packs WHERE username = ? AND expire > ? ORDER BY expire ASC, created_at ASC'
          ).bind(username, nowStr).all();

          return resJson({
            code: 200, msg: '查询成功',
            data: {
              username: user.username,
              data_expire_date: user.data_expire_date,
              data_token: user.data_token,
              data_link_clash: user.data_link_clash,
              data_link_v2ray: user.data_link_v2ray,
              temp_traffic_quota: user.temp_traffic_quota,
              temp_traffic_used: user.temp_traffic_used,
              is_traffic_valid: isTrafficValid,
              days_remaining: daysRemaining,
              packs: packs.results || []
            }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      // ========== 自动续费开关接口 ==========
      if (path === '/api/toggle-auto-renew' && request.method === 'PUT') {
        try {
          const { username, enabled } = await request.json();
          if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);
          await DB.prepare('UPDATE user SET auto_rewn = ? WHERE username = ?').bind(enabled ? 1 : 0, username).run();
          return resJson({ code: 200, msg: 'ok', data: { auto_renew: !!enabled } });
        } catch (err) {
          return resJson({ code: 500, msg: '操作失败', error: err.message }, 500);
        }
      }

      // ========== 查询余额接口 ==========
      if (path === '/api/balance' && request.method === 'GET') {
        try {
          const username = url.searchParams.get('username');
          
          if (!username) {
            return resJson({ code: 400, msg: '缺少username参数' }, 400);
          }
          
          const user = await DB
            .prepare('SELECT balance FROM user WHERE username = ?')
            .bind(username)
            .first();
          
          console.log('余额查询:', { username, balance: user?.balance });
          
          if (user) {
            return resJson({ code: 200, msg: '查询成功', balance: user.balance });
          } else {
            return resJson({ code: 404, msg: '用户不存在' }, 404);
          }
        } catch (err) {
          console.error('Balance query error:', err);
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      // ========== 支付密码接口：GET 查询状态 / POST 设置（6位数字） ==========
      if (path === '/api/pay-password') {
        try {
          // 查询是否已设置
          if (request.method === 'GET') {
            const username = url.searchParams.get('username');
            if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);
            const user = await DB.prepare('SELECT pay_password FROM user WHERE username = ?').bind(username).first();
            if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
            return resJson({ code: 200, hasPayPassword: !!user.pay_password });
          }

          // 设置支付密码
          if (request.method === 'POST') {
            const { username, password, payPassword } = await request.json();
            if (!username || !password || !payPassword) return resJson({ code: 400, msg: '参数不完整' }, 400);
            if (!/^\d{6}$/.test(String(payPassword))) return resJson({ code: 400, msg: '支付密码必须为6位数字' }, 400);
            // 校验登录密码，确认身份
            const user = await DB.prepare('SELECT username FROM user WHERE username = ? AND password = ?').bind(username, password).first();
            if (!user) return resJson({ code: 401, msg: '登录密码错误' }, 401);
            await DB.prepare('UPDATE user SET pay_password = ? WHERE username = ?').bind(String(payPassword), username).run();
            return resJson({ code: 200, msg: '支付密码设置成功' });
          }
        } catch (err) {
          console.error('Pay password error:', err);
          return resJson({ code: 500, msg: '操作失败', error: err.message }, 500);
        }
      }

      // ========== 用户间转账接口 ==========
      if (path === '/api/transfer' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { from, to, amount, password, message } = params;

          if (!from || !to) {
            return resJson({ code: 400, msg: '缺少 from 或 to 参数' }, 400);
          }
          if (from === to) {
            return resJson({ code: 400, msg: '不能转账给自己' }, 400);
          }
          const amt = parseFloat(amount);
          if (isNaN(amt) || amt <= 0) {
            return resJson({ code: 400, msg: '转账金额必须大于0' }, 400);
          }
          if (!password) {
            return resJson({ code: 400, msg: '请输入6位支付密码以确认转账' }, 400);
          }

          // 校验转出用户是否存在 + 支付密码校验
          const sender = await DB
            .prepare('SELECT username, pay_password, balance FROM user WHERE username = ?')
            .bind(from)
            .first();
          if (!sender) {
            return resJson({ code: 404, msg: '转出用户不存在' }, 404);
          }
          if (!sender.pay_password) {
            return resJson({ code: 403, msg: '请先设置6位支付密码' }, 403);
          }
          if (String(sender.pay_password) !== String(password)) {
            return resJson({ code: 401, msg: '支付密码错误，转账被拒绝' }, 401);
          }

          // 校验收款用户是否存在
          const recipient = await DB
            .prepare('SELECT username FROM user WHERE username = ?')
            .bind(to)
            .first();
          if (!recipient) {
            return resJson({ code: 404, msg: '收款用户不存在' }, 404);
          }

          // 防双花：条件扣减，只有余额充足（balance >= amt）才会真正扣减
          const deduct = await DB
            .prepare('UPDATE user SET balance = balance - ? WHERE username = ? AND balance >= ?')
            .bind(amt, from, amt)
            .run();
          if (!deduct.success || deduct.meta.changes === 0) {
            return resJson({ code: 400, msg: '余额不足或转账失败' }, 400);
          }

          // 加款并写入转账流水（同一事务）；任一失败则整体回滚，避免资金或记录丢失
          // 以 UTC 存储，并保留时区标记（ISO 8601 带 Z），避免前端显示时区歧义
          const now = new Date().toISOString();
          const batch = await DB.batch([
            DB.prepare('UPDATE user SET balance = balance + ? WHERE username = ?').bind(amt, to),
            DB.prepare('INSERT INTO transfers (from_user, to_user, amount, created_at, message) VALUES (?, ?, ?, ?, ?)').bind(from, to, amt, now, message ? String(message).slice(0,50) : '')
          ]);
          const addOk = batch[0].success && batch[0].meta.changes > 0;
          const insOk = batch[1].success;
          if (!addOk || !insOk) {
            await DB.batch([
              DB.prepare('UPDATE user SET balance = balance - ? WHERE username = ?').bind(amt, to),
              DB.prepare('UPDATE user SET balance = balance + ? WHERE username = ?').bind(amt, from)
            ]);
            return resJson({ code: 500, msg: '转账失败，已撤销' }, 500);
          }

          const transferId = batch[1].meta.last_row_id;
          const msgTime = new Date().toISOString().slice(0, 19).replace('T', ' ');
          // 通知管理员
          await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
            .bind('immmor', `💰 用户 ${from} 向 ${to} 转账 ¥${amt}`, msgTime).run();
          await notifyAdmin('用户转账', `💰 用户 ${from} 向 ${to} 转账 ¥${amt}`);
          const recvContent = message ? `💰 ${from} 向您转账 ¥${amt}（留言：${String(message).slice(0,50)}）` : `💰 ${from} 向您转账 ¥${amt}`;
          try {
            await DB.prepare('INSERT INTO messages (username, content, created_at, is_read, ref_type, ref_id) VALUES (?, ?, ?, 0, ?, ?)')
              .bind(to, recvContent, msgTime, 'transfer', transferId).run();
          } catch (e) { console.error('收款方消息插入失败:', e); }

          return resJson({ code: 200, msg: '转账成功', from, to, amount: amt });
        } catch (err) {
          console.error('Transfer error:', err);
          return resJson({ code: 500, msg: '转账失败', error: err.message }, 500);
        }
      }

      // ========== 查询转账/收款记录接口 ==========
      if (path === '/api/transfers' && request.method === 'GET') {
        try {
          const username = url.searchParams.get('username');
          const page = Math.max(1, parseInt(url.searchParams.get('page') || '1', 10) || 1);
          const limit = Math.min(50, Math.max(1, parseInt(url.searchParams.get('limit') || '10', 10) || 10));

          if (!username) {
            return resJson({ code: 400, msg: '缺少 username 参数' }, 400);
          }

          const where = 'WHERE from_user = ? OR to_user = ?';
          const params = [username, username];

          const totalRow = await DB.prepare(`SELECT COUNT(*) as c FROM transfers ${where}`).bind(...params).first();
          const total = totalRow?.c || 0;
          const pages = Math.max(1, Math.ceil(total / limit));
          const offset = (page - 1) * limit;

          const rows = await DB.prepare(`SELECT id, from_user, to_user, amount, created_at, message FROM transfers ${where} ORDER BY created_at DESC LIMIT ? OFFSET ?`)
            .bind(...params, limit, offset)
            .all();

          const records = (rows.results || []).map(r => ({
            id: r.id,
            counterparty: r.from_user === username ? r.to_user : r.from_user,
            direction: r.from_user === username ? 'out' : 'in',
            amount: r.amount,
            created_at: r.created_at,
            message: r.message || ''
          }));

          return resJson({
            code: 200,
            data: {
              records,
              pagination: { total, page, pages, limit }
            }
          });
        } catch (err) {
          console.error('Transfers query error:', err);
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      // ========== 修改余额接口 ==========
      if (path === '/api/balance/edit' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { username, balance } = params;
          
          if (!username) {
            return resJson({ code: 400, msg: '缺少username参数' }, 400);
          }
          
          if (balance === undefined || balance === null || isNaN(parseFloat(balance))) {
            return resJson({ code: 400, msg: '缺少有效的balance参数' }, 400);
          }
          
          const newBalance = parseFloat(balance);
          
          const user = await DB
            .prepare('SELECT username FROM user WHERE username = ?')
            .bind(username)
            .first();
          
          if (!user) {
            return resJson({ code: 404, msg: '用户不存在' }, 404);
          }
          
          const result = await DB
            .prepare('UPDATE user SET balance = ? WHERE username = ?')
            .bind(newBalance, username)
            .run();
          
          if (result.success && result.meta.changes > 0) {
            return resJson({ code: 200, msg: '余额修改成功', balance: newBalance });
          } else {
            return resJson({ code: 500, msg: '余额修改失败' }, 500);
          }
        } catch (err) {
          console.error('Balance edit error:', err);
          return resJson({ code: 500, msg: '修改失败', error: err.message }, 500);
        }
      }

      // ========== 账号订单：account_order 表（POST 落库 / GET 查记录，购买记录面板从此加载） ==========
      if (path === '/api/account/orders') {
        try {
          if (request.method === 'POST') {
            const p = await request.json();
            const { username, order_id, item_id, item_name, price, secret, balance_before, balance_after, status } = p;
            if (!username || !order_id) {
              return resJson({ code: 400, msg: '缺少 username 或 order_id 参数' }, 400);
            }
            await DB.prepare('INSERT INTO account_order (order_id, username, item_id, item_name, price, secret, balance_before, balance_after, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)')
              .bind(order_id, username, item_id || '', item_name || '', price || 0, secret || '', (balance_before === undefined ? null : balance_before), (balance_after === undefined ? null : balance_after), status || 'paid', p.created_at || new Date().toLocaleString('zh-CN'))
              .run();
            return resJson({ code: 200, msg: '订单已保存' });
          }
          if (request.method === 'GET') {
            const username = url.searchParams.get('username');
            if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);
            const rows = await DB.prepare('SELECT * FROM account_order WHERE username = ? ORDER BY created_at DESC, id DESC LIMIT 50').bind(username).all();
            const orders = (rows.results || []).map(o => ({
              orderId: o.order_id,
              name: o.item_name,
              itemId: o.item_id,
              price: o.price,
              secret: o.secret,
              balanceBefore: o.balance_before,
              balanceAfter: o.balance_after,
              status: o.status,
              date: o.created_at
            }));
            return resJson({ code: 200, orders });
          }
          return resJson({ code: 405, msg: '方法不允许' }, 405);
        } catch (err) {
          console.error('Account order error:', err);
          return resJson({ code: 500, msg: '操作失败', error: err.message }, 500);
        }
      }

      // ========== 理财：定期存款（1年期 · 年化4% · 到期手动赎回 · 支持多笔） ==========
      // 查询理财状态（返回存款列表）
      if (path === '/api/finance/status' && request.method === 'GET') {
        try {
          const username = url.searchParams.get('username');
          if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);
          const user = await DB.prepare('SELECT balance FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
          const rows = await DB.prepare('SELECT * FROM finance_deposit WHERE username = ? ORDER BY start_time ASC').bind(username).all();
          const deposits = (rows.results || []).map(d => {
            const matured = Date.now() >= new Date(d.maturity_time).getTime();
            return {
              id: d.id,
              principal: d.principal,
              rate: d.rate,
              startTime: d.start_time,
              maturityTime: d.maturity_time,
              matured,
              interest: +(d.principal * d.rate).toFixed(2),
              projectedTotal: +(d.principal * (1 + d.rate)).toFixed(2)
            };
          });
          return resJson({ code: 200, hasDeposit: deposits.length > 0, deposits, balance: user.balance });
        } catch (err) {
          console.error('Finance status error:', err);
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      // 存入定期（先插记录再条件扣减，扣减失败则回滚该记录，避免资金丢失）
      if (path === '/api/finance/deposit' && request.method === 'POST') {
        try {
          const { username, amount, payPassword } = await request.json();
          if (!username || amount === undefined || amount === null || payPassword === undefined) return resJson({ code: 400, msg: '参数不完整' }, 400);
          const amt = parseFloat(amount);
          if (isNaN(amt) || amt <= 0) return resJson({ code: 400, msg: '存入金额必须大于0' }, 400);
          if (amt < 2000) return resJson({ code: 400, msg: '最低存入金额为 ¥2000' }, 400);
          const user = await DB.prepare('SELECT username, balance, pay_password FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
          if (!user.pay_password) return resJson({ code: 403, msg: '请先设置6位支付密码' }, 403);
          if (String(user.pay_password) !== String(payPassword)) return resJson({ code: 401, msg: '支付密码错误' }, 401);
          const now = new Date();
          const maturity = new Date(now.getTime() + 365 * 24 * 60 * 60 * 1000);
          const ins = await DB.prepare('INSERT INTO finance_deposit (username, principal, rate, start_time, maturity_time) VALUES (?, ?, ?, ?, ?)').bind(username, amt, 0.04, now.toISOString(), maturity.toISOString()).run();
          const deduct = await DB.prepare('UPDATE user SET balance = balance - ? WHERE username = ? AND balance >= ?').bind(amt, username, amt).run();
          if (!deduct.success || deduct.meta.changes === 0) {
            await DB.prepare('DELETE FROM finance_deposit WHERE id = ?').bind(ins.meta.last_row_id).run();
            return resJson({ code: 400, msg: '余额不足' }, 400);
          }
          const u2 = await DB.prepare('SELECT balance FROM user WHERE username = ?').bind(username).first();
          return resJson({ code: 200, msg: '存入成功', depositId: ins.meta.last_row_id, projectedTotal: +(amt * 1.04).toFixed(2), balance: u2.balance });
        } catch (err) {
          console.error('Finance deposit error:', err);
          return resJson({ code: 500, msg: '存入失败', error: err.message }, 500);
        }
      }

      // 赎回定期（仅到期可赎，按 id 指定某一笔，返还本金 + 4% 利息）
      if (path === '/api/finance/redeem' && request.method === 'POST') {
        try {
          const { username, payPassword, id } = await request.json();
          if (!username || payPassword === undefined || id === undefined) return resJson({ code: 400, msg: '参数不完整' }, 400);
          const user = await DB.prepare('SELECT username, balance, pay_password FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
          if (!user.pay_password) return resJson({ code: 403, msg: '请先设置6位支付密码' }, 403);
          if (String(user.pay_password) !== String(payPassword)) return resJson({ code: 401, msg: '支付密码错误' }, 401);
          const dep = await DB.prepare('SELECT * FROM finance_deposit WHERE id = ? AND username = ?').bind(id, username).first();
          if (!dep) return resJson({ code: 400, msg: '没有该笔定期存款' }, 400);
          if (Date.now() < new Date(dep.maturity_time).getTime()) {
            const remainDays = Math.ceil((new Date(dep.maturity_time).getTime() - Date.now()) / 86400000);
            return resJson({ code: 400, msg: `未到期，还剩约 ${remainDays} 天`, remainDays });
          }
          const interest = +(dep.principal * dep.rate).toFixed(2);
          const total = +(dep.principal + interest).toFixed(2);
          const add = await DB.prepare('UPDATE user SET balance = balance + ? WHERE username = ?').bind(total, username).run();
          if (!add.success || add.meta.changes === 0) return resJson({ code: 500, msg: '赎回失败' }, 500);
          await DB.prepare('DELETE FROM finance_deposit WHERE id = ?').bind(id).run();
          const u2 = await DB.prepare('SELECT balance FROM user WHERE username = ?').bind(username).first();
          return resJson({ code: 200, msg: '赎回成功', principal: dep.principal, interest, total, balance: u2.balance });
        } catch (err) {
          console.error('Finance redeem error:', err);
          return resJson({ code: 500, msg: '赎回失败', error: err.message }, 500);
        }
      }

      // ========== 贷款：可用额度 = 当前余额的 50%，最低 ¥500；不足则不可贷 ==========
      if (path === '/api/loan/apply' && request.method === 'POST') {
        try {
          const { username, amount, payPassword, days } = await request.json();
          if (!username || amount === undefined || amount === null || payPassword === undefined) return resJson({ code: 400, msg: '参数不完整' }, 400);
          const amt = parseFloat(amount);
          if (isNaN(amt) || amt <= 0) return resJson({ code: 400, msg: '贷款金额必须大于0' }, 400);
          const user = await DB.prepare('SELECT username, balance, pay_password FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
          if (!user.pay_password) return resJson({ code: 403, msg: '请先设置6位支付密码' }, 403);
          if (String(user.pay_password) !== String(payPassword)) return resJson({ code: 401, msg: '支付密码错误' }, 401);
          const balance = +user.balance;
          const limit = Math.floor(balance * 0.5);
          if (limit < 500) return resJson({ code: 400, msg: '当前余额不足，暂不可贷款（需余额≥¥1000）' }, 400);
          if (amt < 500) return resJson({ code: 400, msg: '最低贷款额度为 ¥500' }, 400);
          if (amt > limit) return resJson({ code: 400, msg: '贷款金额不能超过可用额度 ¥' + limit }, 400);
          const add = await DB.prepare('UPDATE user SET balance = balance + ? WHERE username = ?').bind(amt, username).run();
          if (!add.success || add.meta.changes === 0) return resJson({ code: 500, msg: '贷款失败' }, 500);
          const u2 = await DB.prepare('SELECT balance FROM user WHERE username = ?').bind(username).first();
          const nowTime = new Date().toISOString().slice(0, 19).replace('T', ' ');
          try {
            const LOAN_TERM_RATES = { 30: 0.10, 90: 0.10, 180: 0.11, 365: 0.12, 730: 0.14, 1095: 0.16 };
            const termDays = LOAN_TERM_RATES[days] != null ? (parseInt(days, 10) || 365) : 365;
            const termRate = LOAN_TERM_RATES[termDays] != null ? LOAN_TERM_RATES[termDays] : 0.10;
            const dueTime = new Date(Date.now() + termDays * 86400000).toISOString().slice(0, 19).replace('T', ' ');
            await DB.prepare('INSERT INTO loan_record (username, amount, created_at, status, rate, due_at, term_days) VALUES (?, ?, ?, ?, ?, ?, ?)').bind(username, amt, nowTime, 'active', termRate, dueTime, termDays).run();
            // 给管理员发消息
            await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)').bind('immmor', `💸 用户 ${username} 申请贷款 ¥${amt}（当前余额 ¥${u2.balance}）`, nowTime).run();
            await notifyAdmin('用户贷款', `💸 用户 ${username} 申请贷款 ¥${amt}（当前余额 ¥${u2.balance}）`);
          } catch (e) { console.error('Loan record/admin notify error:', e); }
          return resJson({ code: 200, msg: '贷款成功', amount: amt, limit, balance: u2.balance });
        } catch (err) {
          console.error('Loan apply error:', err);
          return resJson({ code: 500, msg: '贷款失败', error: err.message }, 500);
        }
      }

      // ========== 贷款记录查询 ==========
      if (path === '/api/loan/records' && request.method === 'GET') {
        try {
          const username = url.searchParams.get('username');
          if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);
          const rows = await DB.prepare('SELECT * FROM loan_record WHERE username = ? ORDER BY created_at DESC').bind(username).all();
          const records = (rows.results || []).map(r => ({
            id: r.id,
            amount: +r.amount,
            rate: r.rate != null ? +r.rate : 0.10,
            termDays: r.term_days != null ? +r.term_days : null,
            createdAt: r.created_at,
            dueAt: r.due_at,
            status: r.status,
            repaidAt: r.repaid_at,
            interest: r.interest != null ? +r.interest : null,
            totalRepaid: r.total_repaid != null ? +r.total_repaid : null
          }));
          return resJson({ code: 200, records });
        } catch (err) {
          console.error('Loan records error:', err);
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      // ========== 贷款还款（支持提前还款，利息按实际天数计，年化10%） ==========
      if (path === '/api/loan/repay' && request.method === 'POST') {
        try {
          const { username, loanId, payPassword } = await request.json();
          if (!username || loanId === undefined || loanId === null || payPassword === undefined) return resJson({ code: 400, msg: '参数不完整' }, 400);
          const user = await DB.prepare('SELECT username, balance, pay_password FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
          if (!user.pay_password) return resJson({ code: 403, msg: '请先设置6位支付密码' }, 403);
          if (String(user.pay_password) !== String(payPassword)) return resJson({ code: 401, msg: '支付密码错误' }, 401);
          const loan = await DB.prepare('SELECT * FROM loan_record WHERE id = ? AND username = ?').bind(loanId, username).first();
          if (!loan) return resJson({ code: 404, msg: '贷款记录不存在' }, 404);
          if (loan.status === 'repaid') return resJson({ code: 400, msg: '该笔贷款已还清' }, 400);
          const principal = +loan.amount;
          const rate = loan.rate != null ? +loan.rate : 0.10;
          const start = new Date(loan.created_at).getTime();
          const due = loan.due_at ? new Date(loan.due_at).getTime() : start + 365 * 86400000;
          const end = Math.min(Date.now(), due);
          const days = Math.max(0, Math.floor((end - start) / 86400000));
          const interest = Math.round(principal * rate * days / 365 * 100) / 100;
          const total = Math.round((principal + interest) * 100) / 100;
          const nowTime = new Date().toISOString().slice(0, 19).replace('T', ' ');
          if (+user.balance < total) return resJson({ code: 400, msg: '余额不足，无法还款（需 ¥' + total + '）' }, 400);
          const upd = await DB.prepare('UPDATE user SET balance = balance - ? WHERE username = ?').bind(total, username).run();
          if (!upd.success || upd.meta.changes === 0) return resJson({ code: 500, msg: '还款失败' }, 500);
          await DB.prepare("UPDATE loan_record SET status='repaid', repaid_at=?, interest=?, total_repaid=? WHERE id=?").bind(nowTime, interest, total, loanId).run();
          try {
            await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)').bind('immmor', `💸 用户 ${username} 还款 ¥${total}（本金 ¥${principal}，利息 ¥${interest}）`, nowTime).run();
            await notifyAdmin('用户还款', `💸 用户 ${username} 还款 ¥${total}（本金 ¥${principal}，利息 ¥${interest}）`);
          } catch (e) { console.error('Loan repay admin notify error:', e); }
          const u3 = await DB.prepare('SELECT balance FROM user WHERE username = ?').bind(username).first();
          return resJson({ code: 200, msg: '还款成功', amount: total, principal, interest, balance: u3.balance, limit: Math.floor(+u3.balance * 0.5) });
        } catch (err) {
          console.error('Loan repay error:', err);
          return resJson({ code: 500, msg: '还款失败', error: err.message }, 500);
        }
      }

      // ========== 修改用户完整信息接口 ==========
      if (path === '/api/user/edit' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { username, password, balance, v_expire_date, learn_vip_expire_date, monthly_quota, v_token, invite_code, v_link_clash, v_link_v2ray, trusted, login_info, price_plan, vorders, fetch_link, security_answer, auto_rewn, remark, free_expire_date, last_checkin } = params;
          
          if (!username) {
            return resJson({ code: 400, msg: '缺少username参数' }, 400);
          }
          
          const user = await DB
            .prepare('SELECT rowid FROM user WHERE username = ?')
            .bind(username)
            .first();
          
          if (!user) {
            return resJson({ code: 404, msg: '用户不存在' }, 404);
          }
          
          const updates = [];
          const values = [];
          
          if (password !== undefined && password !== null && password !== '') {
            updates.push('password = ?');
            values.push(password);
          }
          if (balance !== undefined && balance !== null) {
            updates.push('balance = ?');
            values.push(balance);
          }
          if (v_expire_date !== undefined) {
            updates.push('v_expire_date = ?');
            values.push(v_expire_date);
          }
          if (learn_vip_expire_date !== undefined) {
            updates.push('learn_vip_expire_date = ?');
            values.push(learn_vip_expire_date);
          }
          if (monthly_quota !== undefined && monthly_quota !== null) {
            updates.push('monthly_quota = ?');
            values.push(monthly_quota);
          }
          if (v_token !== undefined) {
            updates.push('v_token = ?');
            values.push(v_token);
          }
          if (invite_code !== undefined) {
            updates.push('invite_code = ?');
            values.push(invite_code);
          }
          if (v_link_clash !== undefined) {
            updates.push('v_link_clash = ?');
            values.push(v_link_clash);
          }
          if (v_link_v2ray !== undefined) {
            updates.push('v_link_v2ray = ?');
            values.push(v_link_v2ray);
          }
          if (trusted !== undefined) {
            updates.push('trusted = ?');
            values.push(trusted);
          }
          if (price_plan !== undefined) {
            updates.push('price_plan = ?');
            values.push(price_plan);
          }
          if (login_info !== undefined) {
            updates.push('login_info = ?');
            values.push(login_info);
          }
          if (vorders !== undefined) {
            updates.push('vorders = ?');
            values.push(vorders);
          }
          if (fetch_link !== undefined) {
            updates.push('fetch_link = ?');
            values.push(fetch_link);
          }
          if (security_answer !== undefined) {
            updates.push('security_answer = ?');
            values.push(security_answer);
          }
          if (free_expire_date !== undefined) {
            updates.push('free_expire_date = ?');
            values.push(free_expire_date);
          }
          if (last_checkin !== undefined) {
            updates.push('last_checkin = ?');
            values.push(last_checkin);
          }
          if (auto_rewn !== undefined) {
            updates.push('auto_rewn = ?');
            values.push(auto_rewn);
          }
          if (remark !== undefined) {
            updates.push('remark = ?');
            values.push(remark);
          }
          
          if (updates.length === 0) {
            return resJson({ code: 400, msg: '没有需要更新的字段' }, 400);
          }
          
          values.push(username);
          const sql = `UPDATE user SET ${updates.join(', ')} WHERE username = ?`;
          
          const result = await DB
            .prepare(sql)
            .bind(...values)
            .run();
          
          if (result.success) {
            return resJson({ code: 200, msg: '用户信息修改成功' });
          } else {
            return resJson({ code: 500, msg: '修改失败' }, 500);
          }
        } catch (err) {
          console.error('User edit error:', err);
          return resJson({ code: 500, msg: '修改失败', error: err.message }, 500);
        }
      }

      // ========== VIP节点接口 ==========
      if (path === '/vip/clash' && request.method === 'GET') {
        try {
          const vToken = url.searchParams.get('v');
          
          if (!vToken) {
            return resJson({ code: 400, msg: '缺少v参数' }, 400);
          }
          
          const user = await DB
            .prepare('SELECT v_expire_date, v_token, monthly_quota, used_quota, quota_reset_date, username, v_link_clash, fetch_link FROM user WHERE v_token = ?')
            .bind(vToken)
            .first();
          
          if (!user) {
            return resJson({ code: 404, msg: 'Token无效' }, 404);
          }
          
          const now = new Date();
          const expireDate = user.v_expire_date ? new Date(user.v_expire_date) : null;
          
          if (!expireDate || expireDate < now) {
            const expiredConfig = `mixed-port: 7890
allow-lan: false
bind-address: "*"
mode: rule
log-level: info
dns:
  enable: true
  nameserver:
    - 1.1.1.1
    - 8.8.8.8
proxies:
  - name: "VIP-Expired-Server"
    type: vmess
    server: expired.phantom.funbua.uk
    port: 443
    uuid: ${crypto.randomUUID()}
    alterId: 0
    cipher: auto
    tls: true
    servername: expired.phantom.funbua.uk
proxy-groups:
  - name: "PROXY"
    type: select
    proxies:
      - "VIP-Expired-Server"
rules:
  - MATCH,PROXY`;
            return new Response(expiredConfig, {
              headers: {
                'Content-Type': 'text/yaml; charset=utf-8',
                'Access-Control-Allow-Origin': '*',
                'Content-Disposition': `attachment; filename="phantom-expired.yaml"`
              }
            });
          }
          
          const year = now.getFullYear();
          const month = String(now.getMonth() + 1).padStart(2, '0');
          const day = String(now.getDate()).padStart(2, '0');
          
          const vipUrl = user.v_link_clash;
          
          // 获取VIP Clash配置
          const response = await fetch(vipUrl);
          
          if (!response.ok) {
            return resJson({ code: 404, msg: 'VIP节点配置不存在' }, 404);
          }
          
          const configText = await response.text();
          
          // 记录用户调用
          const beijingTime = new Date(now.getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const fetchLink = user.fetch_link ? JSON.parse(user.fetch_link) : [];
          fetchLink.unshift({ type: 'vip', protocol: 'clash', fetchTime: beijingTime, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: new URL(request.url).hostname, link: vipUrl });
          if (fetchLink.length > 50) fetchLink.pop();
          await DB.prepare('UPDATE user SET fetch_link = ? WHERE username = ?').bind(JSON.stringify(fetchLink), user.username).run();
          
          return new Response(configText, {
            headers: {
              'Content-Type': 'text/yaml; charset=utf-8',
              'Access-Control-Allow-Origin': '*',
              'Content-Disposition': `attachment; filename="phantom.yaml"`
            }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '获取VIP节点配置失败', error: err.message }, 500);
        }
      }

      // ========== VIP V2Ray节点接口 ==========
      if (path === '/vip/v2ray' && request.method === 'GET') {
        try {
          const vToken = url.searchParams.get('v');
          
          if (!vToken) {
            return resJson({ code: 400, msg: '缺少v参数' }, 400);
          }
          
          const user = await DB
            .prepare('SELECT v_expire_date, v_token, username, v_link_v2ray, fetch_link FROM user WHERE v_token = ?')
            .bind(vToken)
            .first();
          
          if (!user) {
            return resJson({ code: 404, msg: 'Token无效' }, 404);
          }
          
          const now = new Date();
          const expireDate = user.v_expire_date ? new Date(user.v_expire_date) : null;
          
          if (!expireDate || expireDate < now) {
            const v2rayConfig = JSON.stringify({
              v: '2',
              ps: 'VIP-Expired-Server',
              add: 'expired.phantom.funbua.uk',
              port: '443',
              id: crypto.randomUUID(),
              aid: '0',
              net: 'ws',
              type: 'none',
              host: '',
              path: '',
              tls: 'tls',
              sni: 'expired.phantom.funbua.uk'
            });
            const expiredConfig = 'vmess://' + btoa(v2rayConfig);
            return new Response(expiredConfig, {
              headers: {
                'Content-Type': 'text/plain; charset=utf-8',
                'Access-Control-Allow-Origin': '*',
                'Content-Disposition': `attachment; filename="phantom-expired.txt"`
              }
            });
          }
          
          const vipV2rayUrl = user.v_link_v2ray;
          
          const response = await fetch(vipV2rayUrl);
          
          if (!response.ok) {
            return resJson({ code: 404, msg: 'VIP节点配置不存在' }, 404);
          }
          
          const configText = await response.text();
          const year = now.getFullYear();
          const month = String(now.getMonth() + 1).padStart(2, '0');
          const day = String(now.getDate()).padStart(2, '0');
          
          // 记录用户调用
          const beijingTime = new Date(now.getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const fetchLink = user.fetch_link ? JSON.parse(user.fetch_link) : [];
          fetchLink.unshift({ type: 'vip', protocol: 'v2ray', fetchTime: beijingTime, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: new URL(request.url).hostname, link: vipV2rayUrl });
          if (fetchLink.length > 50) fetchLink.pop();
          await DB.prepare('UPDATE user SET fetch_link = ? WHERE username = ?').bind(JSON.stringify(fetchLink), user.username).run();
          
          return new Response(configText, {
            headers: {
              'Content-Type': 'text/plain; charset=utf-8',
              'Access-Control-Allow-Origin': '*',
              'Content-Disposition': `attachment; filename="phantom.txt"`
            }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '获取VIP节点配置失败', error: err.message }, 500);
        }
      }

      // ========== 临时流量包 Clash节点接口 ==========
      if (path === '/traffic/clash' && request.method === 'GET') {
        try {
          const dToken = url.searchParams.get('v');
          if (!dToken) return resJson({ code: 400, msg: '缺少v参数' }, 400);
          const user = await DB
            .prepare('SELECT data_expire_date, data_token, username, data_link_clash, fetch_link FROM user WHERE data_token = ?')
            .bind(dToken)
            .first();
          if (!user) return resJson({ code: 404, msg: 'Token无效' }, 404);
          const now = new Date();
          const expireDate = user.data_expire_date ? new Date(user.data_expire_date) : null;
          if (!expireDate || expireDate < now) {
            const expiredConfig = `mixed-port: 7890
allow-lan: false
bind-address: "*"
mode: rule
log-level: info
dns:
  enable: true
  nameserver:
    - 1.1.1.1
    - 8.8.8.8
proxies:
  - name: "Traffic-Expired-Server"
    type: vmess
    server: expired.phantom.funbua.uk
    port: 443
    uuid: ${crypto.randomUUID()}
    alterId: 0
    cipher: auto
    tls: true
    servername: expired.phantom.funbua.uk
proxy-groups:
  - name: "PROXY"
    type: select
    proxies:
      - "Traffic-Expired-Server"
rules:
  - MATCH,PROXY`;
            return new Response(expiredConfig, {
              headers: { 'Content-Type': 'text/yaml; charset=utf-8', 'Access-Control-Allow-Origin': '*', 'Content-Disposition': `attachment; filename="traffic-expired.yaml"` }
            });
          }
          const trafficUrl = user.data_link_clash;
          const response = await fetch(trafficUrl);
          if (!response.ok) return resJson({ code: 404, msg: '流量包节点配置不存在' }, 404);
          const configText = await response.text();
          const beijingTime = new Date(now.getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const fetchLink = user.fetch_link ? JSON.parse(user.fetch_link) : [];
          fetchLink.unshift({ type: 'traffic', protocol: 'clash', fetchTime: beijingTime, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: new URL(request.url).hostname, link: trafficUrl });
          if (fetchLink.length > 50) fetchLink.pop();
          await DB.prepare('UPDATE user SET fetch_link = ? WHERE username = ?').bind(JSON.stringify(fetchLink), user.username).run();
          return new Response(configText, {
            headers: { 'Content-Type': 'text/yaml; charset=utf-8', 'Access-Control-Allow-Origin': '*', 'Content-Disposition': `attachment; filename="traffic.yaml"` }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '获取流量包节点配置失败', error: err.message }, 500);
        }
      }

      // ========== 临时流量包 V2Ray节点接口 ==========
      if (path === '/traffic/v2ray' && request.method === 'GET') {
        try {
          const dToken = url.searchParams.get('v');
          if (!dToken) return resJson({ code: 400, msg: '缺少v参数' }, 400);
          const user = await DB
            .prepare('SELECT data_expire_date, data_token, username, data_link_v2ray, fetch_link FROM user WHERE data_token = ?')
            .bind(dToken)
            .first();
          if (!user) return resJson({ code: 404, msg: 'Token无效' }, 404);
          const now = new Date();
          const expireDate = user.data_expire_date ? new Date(user.data_expire_date) : null;
          if (!expireDate || expireDate < now) {
            const v2rayConfig = JSON.stringify({ v: '2', ps: 'Traffic-Expired-Server', add: 'expired.phantom.funbua.uk', port: '443', id: crypto.randomUUID(), aid: '0', net: 'ws', type: 'none', host: '', path: '', tls: 'tls', sni: 'expired.phantom.funbua.uk' });
            const expiredConfig = 'vmess://' + btoa(v2rayConfig);
            return new Response(expiredConfig, {
              headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Access-Control-Allow-Origin': '*', 'Content-Disposition': `attachment; filename="traffic-expired.txt"` }
            });
          }
          const trafficUrl = user.data_link_v2ray;
          const response = await fetch(trafficUrl);
          if (!response.ok) return resJson({ code: 404, msg: '流量包节点配置不存在' }, 404);
          const configText = await response.text();
          const beijingTime = new Date(now.getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const fetchLink = user.fetch_link ? JSON.parse(user.fetch_link) : [];
          fetchLink.unshift({ type: 'traffic', protocol: 'v2ray', fetchTime: beijingTime, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: new URL(request.url).hostname, link: trafficUrl });
          if (fetchLink.length > 50) fetchLink.pop();
          await DB.prepare('UPDATE user SET fetch_link = ? WHERE username = ?').bind(JSON.stringify(fetchLink), user.username).run();
          return new Response(configText, {
            headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Access-Control-Allow-Origin': '*', 'Content-Disposition': `attachment; filename="traffic.txt"` }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '获取流量包节点配置失败', error: err.message }, 500);
        }
      }

      // ========== 签到接口 ==========
      if (path === '/api/checkin' && request.method === 'POST') {
        try {
          const { username, timezoneOffset } = await request.json();
          if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);

          const user = await DB.prepare('SELECT last_checkin, free_expire_date FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);

          const offset = typeof timezoneOffset === 'number' ? timezoneOffset : 0;
          const now = new Date();
          const localDate = new Date(now.getTime() - offset * 60 * 1000);
          const todayStr = localDate.toISOString().slice(0, 10);

          // 判重按"用户本地日期"：兼容老格式（YYYY-MM-DD 即本地日期）与新格式（ISO 时间戳）
          let lastLocalDate = '';
          if (user.last_checkin) {
            if (/^\d{4}-\d{2}-\d{2}$/.test(user.last_checkin)) lastLocalDate = user.last_checkin;
            else {
              const t = new Date(user.last_checkin).getTime();
              if (!isNaN(t)) lastLocalDate = new Date(t - offset * 60 * 1000).toISOString().slice(0, 10);
            }
          }
          if (lastLocalDate === todayStr) {
            return resJson({ code: 200, msg: '今日已签到', free_expire_date: user.free_expire_date });
          }

          const localEndOfDay = new Date(now.getTime() - offset * 60 * 1000);
          localEndOfDay.setUTCHours(23, 59, 59, 999);
          const expireDate = new Date(localEndOfDay.getTime() + offset * 60 * 1000);

          // last_checkin 改存完整时间戳（UTC ISO），后台可显示到分钟
          await DB.prepare('UPDATE user SET last_checkin = ?, free_expire_date = ? WHERE username = ?')
            .bind(now.toISOString(), expireDate.toISOString(), username).run();

          return resJson({ code: 200, msg: '签到成功，免费节点有效期至今日23:59', free_expire_date: expireDate.toISOString(), last_checkin: now.toISOString() });
        } catch (err) {
          return resJson({ code: 500, msg: '签到失败', error: err.message }, 500);
        }
      }

      // ========== 免费节点接口 ==========
      if (path === '/free/clash' && request.method === 'GET') {
        try {
          let username = url.searchParams.get('username');
          
          if (!username) {
            return resJson({ code: 400, msg: '缺少 username 参数' }, 400);
          }
          
          // URL 解码用户名（处理邮箱等特殊字符）
          try {
            username = decodeURIComponent(username);
          } catch (e) {
            // 如果解码失败，使用原始值
          }
          
          // 验证用户是否存在并检查免费节点有效期
          const user = await DB.prepare('SELECT fetch_link, free_expire_date FROM user WHERE username = ?').bind(username).first();
          if (!user) {
            return resJson({ code: 404, msg: '用户不存在' }, 404);
          }
          
          // 检查免费节点是否过期
          const now = new Date();
          if (!user.free_expire_date || new Date(user.free_expire_date) < now) {
            const mockConfig = `mixed-port: 7890
allow-lan: true
mode: rule
log-level: info
dns:
  servers:
    - 8.8.8.8
    - 1.1.1.1
proxies:
  - name: "FREE_EXPIRED_SIGNIN_REQUIRED"
    type: vmess
    server: expired.freenode.local
    port: 8080
    uuid: 00000000-0000-0000-0000-000000000000
    alterId: 0
    cipher: auto
    tls: false
    skip-cert-verify: true
proxy-groups:
  - name: "🚀 免费节点已到期，请重新签到"
    type: select
    proxies:
      - FREE_EXPIRED_SIGNIN_REQUIRED
rules:
  - MATCH,🚀 免费节点已到期，请重新签到
`;
            return new Response(mockConfig, {
              headers: {
                'Content-Type': 'text/yaml; charset=utf-8',
                'Access-Control-Allow-Origin': '*',
                'Content-Disposition': 'attachment; filename="phantom-free.yaml"'
              }
            });
          }
          
          // 根据当前日期生成链接（获取昨天的配置文件）
          // 减去1天获取昨天的日期
          const yesterday = new Date(now.getTime() - 24 * 60 * 60 * 1000);
          const year = yesterday.getFullYear();
          const month = String(yesterday.getMonth() + 1).padStart(2, '0');
          const day = String(yesterday.getDate()).padStart(2, '0');
          
          const clashUrl = `https://node.clashnode.top/uploads/${year}/${month}/0-${year}${month}${day}.yaml`;
          
          // 获取 Clash 配置
          const response = await fetch(clashUrl);
          
          if (!response.ok) {
            return resJson({ code: 404, msg: '节点配置不存在' }, 404);
          }
          
          const configText = await response.text();
          
          // 记录用户调用
          const beijingTime = new Date(now.getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const fetchLink = user.fetch_link ? JSON.parse(user.fetch_link) : [];
          fetchLink.unshift({ type: 'free', protocol: 'clash', fetchTime: beijingTime, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: new URL(request.url).hostname, link: clashUrl });
          if (fetchLink.length > 50) fetchLink.pop();
          await DB.prepare('UPDATE user SET fetch_link = ? WHERE username = ?').bind(JSON.stringify(fetchLink), username).run();
          
          return new Response(configText, {
            headers: {
              'Content-Type': 'text/yaml; charset=utf-8',
              'Access-Control-Allow-Origin': '*',
              'Content-Disposition': `attachment; filename="phantom-free.yaml"`
            }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '获取节点配置失败', error: err.message }, 500);
        }
      }

      if (path === '/free/v2ray' && request.method === 'GET') {
        try {
          let username = url.searchParams.get('username');
          
          if (!username) {
            return resJson({ code: 400, msg: '缺少 username 参数' }, 400);
          }
          
          // URL 解码用户名（处理邮箱等特殊字符）
          try {
            username = decodeURIComponent(username);
          } catch (e) {
            // 如果解码失败，使用原始值
          }
          
          // 验证用户是否存在并检查免费节点有效期
          const user = await DB.prepare('SELECT fetch_link, free_expire_date FROM user WHERE username = ?').bind(username).first();
          if (!user) {
            return resJson({ code: 404, msg: '用户不存在' }, 404);
          }
          
          // 检查免费节点是否过期
          const now = new Date();
          if (!user.free_expire_date || new Date(user.free_expire_date) < now) {
            const mockConfig = `{
  "v": "2",
  "ps": "🚀 免费节点已到期，请重新签到",
  "add": "expired.freenode.local",
  "port": "8080",
  "id": "00000000-0000-0000-0000-000000000000",
  "aid": "0",
  "net": "tcp",
  "type": "none",
  "host": "",
  "path": "",
  "tls": ""
}`;
            return new Response(mockConfig, {
              headers: {
                'Content-Type': 'text/plain; charset=utf-8',
                'Access-Control-Allow-Origin': '*',
                'Content-Disposition': 'attachment; filename="phantom-free.txt"'
              }
            });
          }
          
          // 根据当前日期生成链接（获取昨天的配置文件）
          // 减去 1 天获取昨天的日期
          const yesterday = new Date(now.getTime() - 24 * 60 * 60 * 1000);
          const year = yesterday.getFullYear();
          const month = String(yesterday.getMonth() + 1).padStart(2, '0');
          const day = String(yesterday.getDate()).padStart(2, '0');
          
          const v2rayUrl = `https://node.clashnode.top/uploads/${year}/${month}/0-${year}${month}${day}.txt`;
          
          // 获取 V2Ray 配置
          const response = await fetch(v2rayUrl);
          
          if (!response.ok) {
            return resJson({ code: 404, msg: '节点配置不存在' }, 404);
          }
          
          const configText = await response.text();
          
          // 记录用户调用
          const beijingTime = new Date(now.getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const fetchLink = user.fetch_link ? JSON.parse(user.fetch_link) : [];
          fetchLink.unshift({ type: 'free', protocol: 'v2ray', fetchTime: beijingTime, ip: request.headers.get('CF-Connecting-IP') || 'unknown', location: [request.headers.get('CF-IPCountry'), request.headers.get('CF-IPRegion'), request.headers.get('CF-IPCity')].filter(Boolean).join(' ') || 'unknown', domain: new URL(request.url).hostname, link: v2rayUrl });
          if (fetchLink.length > 50) fetchLink.pop();
          await DB.prepare('UPDATE user SET fetch_link = ? WHERE username = ?').bind(JSON.stringify(fetchLink), username).run();
          
          return new Response(configText, {
            headers: {
              'Content-Type': 'text/plain; charset=utf-8',
              'Access-Control-Allow-Origin': '*',
              'Content-Disposition': `attachment; filename="phantom-free.txt"`
            }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '获取节点配置失败', error: err.message }, 500);
        }
      }

      // ========== 保存合同接口 ==========
      if (path === '/api/contract/save' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { username, contractTitle, contractContent, signatureImages } = params;
          
          if (!username || !contractContent) {
            return resJson({ code: 400, msg: '缺少必要参数' }, 400);
          }
          
          const contractId = 'contract_' + Date.now() + '_' + Math.random().toString(36).substr(2, 9);
          const shareToken = Math.random().toString(36).substr(2, 16) + Date.now().toString(36);
          const now = new Date().toISOString().slice(0, 19).replace('T', ' ');
          
          // 插入合同记录
          const result = await DB
            .prepare('INSERT INTO contracts (contract_id, username, contract_title, contract_content, signature_images, share_token, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
            .bind(contractId, username, contractTitle || '未命名合同', contractContent, JSON.stringify(signatureImages || {}), shareToken, now, now)
            .run();
          
          if (result.success) {
            return resJson({
              code: 200,
              msg: '合同保存成功',
              data: {
                contractId: contractId,
                shareToken: shareToken,
                shareUrl: `/api/contract/view?token=${shareToken}`
              }
            });
          } else {
            return resJson({ code: 500, msg: '保存失败，请重试' }, 500);
          }
        } catch (err) {
          console.error('保存合同错误:', err);
          return resJson({ code: 500, msg: '保存失败', error: err.message }, 500);
        }
      }

      // ========== 查看分享合同接口 ==========
      if (path === '/api/contract/view' && request.method === 'GET') {
        try {
          const token = url.searchParams.get('token');
          
          if (!token) {
            return resJson({ code: 400, msg: '缺少 token 参数' }, 400);
          }
          
          const contract = await DB
            .prepare('SELECT * FROM contracts WHERE share_token = ?')
            .bind(token)
            .first();
          
          if (!contract) {
            return resJson({ code: 404, msg: '合同不存在' }, 404);
          }
          
          // 增加查看次数
          await DB
            .prepare('UPDATE contracts SET view_count = view_count + 1 WHERE share_token = ?')
            .bind(token)
            .run();
          
          // 返回HTML页面而不是JSON
          const html = `<!DOCTYPE html>
<html lang="zh-CN">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>${contract.contract_title}</title>
    <style>
        body {
            font-family: 'PingFang SC', 'Microsoft YaHei', sans-serif;
            background-color: #f8fafc;
            margin: 0;
            padding: 20px;
            color: #1e293b;
        }
        .contract-paper {
            background: white;
            padding: 60px 80px;
            box-shadow: 0 10px 25px -5px rgba(0, 0, 0, 0.1);
            border-radius: 4px;
            line-height: 1.8;
        }
        h1 { text-align: center; color: #0f172a; margin-bottom: 40px; }
        h2 { border-bottom: 2px solid #e2e8f0; padding-bottom: 8px; margin-top: 30px; }
        .editable-field {
            background-color: #fffbeb;
            border-bottom: 1px dashed #f59e0b;
            padding: 0 5px;
        }
        .signature-section {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 40px;
            margin-top: 50px;
        }
        .sig-box {
            border: 2px dashed #cbd5e1;
            padding: 15px;
            border-radius: 8px;
            text-align: center;
        }
        @media (max-width: 768px) {
            .contract-paper { padding: 30px 20px; }
            .signature-section { grid-template-columns: 1fr; }
        }
        @media print {
            body { background: white; padding: 0; }
            .contract-paper { box-shadow: none; }
        }
    </style>
</head>
<body>
    <div class="contract-paper">
${contract.contract_content.replace(/<script[^>]*>.*?<\/script>/gi, '')}
    </div>
</body>
</html>`;
          
          return new Response(html, {
            headers: {
              'Content-Type': 'text/html; charset=utf-8',
              'Access-Control-Allow-Origin': '*'
            }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      // ========== 获取用户合同列表接口 ==========
      if (path === '/api/contract/list' && request.method === 'GET') {
        try {
          const username = url.searchParams.get('username');
          
          if (!username) {
            return resJson({ code: 400, msg: '缺少 username 参数' }, 400);
          }
          
          const contracts = await DB
            .prepare('SELECT contract_id, contract_title, share_token, created_at, updated_at, view_count FROM contracts WHERE username = ? ORDER BY created_at DESC')
            .bind(username)
            .all();
          
          return resJson({
            code: 200,
            msg: '查询成功',
            data: contracts.results || []
          });
        } catch (err) {
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      // ========== 删除合同接口 ==========
      if (path === '/api/contract/delete' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { username, contractId } = params;
          
          if (!username || !contractId) {
            return resJson({ code: 400, msg: '缺少必要参数' }, 400);
          }
          
          // 验证合同所有权
          const contract = await DB
            .prepare('SELECT * FROM contracts WHERE contract_id = ? AND username = ?')
            .bind(contractId, username)
            .first();
          
          if (!contract) {
            return resJson({ code: 404, msg: '合同不存在或无权删除' }, 404);
          }
          
          const result = await DB
            .prepare('DELETE FROM contracts WHERE contract_id = ? AND username = ?')
            .bind(contractId, username)
            .run();
          
          if (result.success) {
            return resJson({ code: 200, msg: '删除成功' });
          } else {
            return resJson({ code: 500, msg: '删除失败' }, 500);
          }
        } catch (err) {
          return resJson({ code: 500, msg: '删除失败', error: err.message }, 500);
        }
      }

      // ========== 重置VIP Token接口 ==========
      if (path === '/api/reset-vtoken' && request.method === 'PUT') {
        try {
          const params = await request.json();
          const { username } = params;
          
          if (!username) {
            return resJson({ code: 400, msg: '缺少username参数' }, 400);
          }
          
          const now = new Date();
          
          const linkConfig = await DB
            .prepare('SELECT key, value FROM link WHERE key IN (?, ?, ?, ?)')
            .bind('clash_monthly', 'v2ray_monthly', 'clash_yearly', 'v2ray_yearly')
            .all();
          
          const config = {};
          linkConfig.results.forEach(row => {
            config[row.key] = row.value;
          });
          
          const user = await DB
            .prepare('SELECT username, v_expire_date, v_token, v_link_clash, v_link_v2ray FROM user WHERE username = ?')
            .bind(username)
            .first();
          
          if (!user) {
            return resJson({ code: 404, msg: '用户不存在' }, 404);
          }
          
          if (!user.v_expire_date || new Date(user.v_expire_date) <= now) {
            return resJson({ code: 403, msg: 'VIP已过期或未开通，无法重置Token' }, 403);
          }
          
          const newVToken = generateVToken();
          
          const result = await DB
            .prepare('UPDATE user SET v_token = ?, v_link_clash = ?, v_link_v2ray = ? WHERE username = ?')
            .bind(newVToken, config.clash_monthly, config.v2ray_monthly, username)
            .run();
          
          if (result.success && result.meta.changes > 0) {
            const updatedUser = await DB
              .prepare('SELECT username, v_expire_date, v_token, v_link_clash, v_link_v2ray FROM user WHERE username = ?')
              .bind(username)
              .first();
            
            return resJson({
              code: 200,
              msg: 'Token重置成功',
              data: {
                username: updatedUser.username,
                v_expire_date: updatedUser.v_expire_date,
                v_token: updatedUser.v_token,
                v_link_clash: updatedUser.v_link_clash,
                v_link_v2ray: updatedUser.v_link_v2ray
              }
            });
          } else {
            return resJson({ code: 500, msg: 'Token重置失败，请重试' }, 500);
          }
        } catch (err) {
          console.error('重置Token错误:', err);
          return resJson({ code: 500, msg: 'Token重置失败', error: err.message }, 500);
        }
      }

      // ========== 生成/重置临时流量包 data_token ==========
      if (path === '/api/reset-dtoken' && request.method === 'PUT') {
        try {
          const params = await request.json();
          const { username, p_token: bodyToken } = params;
          const authToken = bodyToken || (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '').trim();
          if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);
          if (!authToken) return resJson({ code: 401, msg: '缺少 p_token，请先登录' }, 401);
          const tokenUser = await DB.prepare('SELECT username FROM user WHERE p_token = ?').bind(authToken).first();
          if (!tokenUser || tokenUser.username !== username) {
            return resJson({ code: 403, msg: '无权操作该账号' }, 403);
          }

          // 流量包配置地址：优先流量包专用（clash_traffic/v2ray_traffic），缺省回退到月付链接
          const linkConfig = await DB
            .prepare('SELECT key, value FROM link WHERE key IN (?, ?, ?, ?)')
            .bind('clash_traffic', 'v2ray_traffic', 'clash_monthly', 'v2ray_monthly')
            .all();
          const config = {};
          (linkConfig.results || []).forEach(row => { config[row.key] = row.value; });
          const clashUrl = config.clash_traffic || config.clash_monthly || '';
          const v2rayUrl = config.v2ray_traffic || config.v2ray_monthly || '';

          const user = await DB.prepare('SELECT username, data_token, data_expire_date, data_link_clash, data_link_v2ray, temp_traffic_quota, temp_traffic_used FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);

          // 仅当令牌或配置链接缺失时才补全；有效期 data_expire_date 由购买决定，这里不擅自给有效期
          if (user.data_token && user.data_link_clash && user.data_link_v2ray) {
            return resJson({ code: 200, msg: 'Token仍有效', data: { username: user.username, data_token: user.data_token, data_expire_date: user.data_expire_date, data_link_clash: user.data_link_clash, data_link_v2ray: user.data_link_v2ray, temp_traffic_quota: user.temp_traffic_quota, temp_traffic_used: user.temp_traffic_used } });
          }

          const newDToken = generateVToken();
          const result = await DB.prepare('UPDATE user SET data_token = ?, data_link_clash = ?, data_link_v2ray = ? WHERE username = ?')
            .bind(newDToken, clashUrl, v2rayUrl, username)
            .run();
          if (result.success && result.meta.changes > 0) {
            const updated = await DB.prepare('SELECT username, data_expire_date, data_token, data_link_clash, data_link_v2ray, temp_traffic_quota, temp_traffic_used FROM user WHERE username = ?').bind(username).first();
            return resJson({ code: 200, msg: 'Token生成成功', data: { username: updated.username, data_token: updated.data_token, data_expire_date: updated.data_expire_date, data_link_clash: updated.data_link_clash, data_link_v2ray: updated.data_link_v2ray, temp_traffic_quota: updated.temp_traffic_quota, temp_traffic_used: updated.temp_traffic_used } });
          }
          return resJson({ code: 500, msg: 'Token生成失败，请重试' }, 500);
        } catch (err) {
          console.error('生成data_token错误:', err);
          return resJson({ code: 500, msg: 'Token生成失败', error: err.message }, 500);
        }
      }

      // ========== 发送消息接口 ==========
      if (path === '/api/send-message' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { content, target, username } = params;
          
          if (!content) {
            return resJson({ code: 400, msg: '内容不能为空' }, 400);
          }
          
          if (target === 'single' && !username) {
            return resJson({ code: 400, msg: '请指定用户名' }, 400);
          }
          
          const now = new Date().toISOString().slice(0, 19).replace('T', ' ');
          
          const targetSql = {
            all: '',
            vip: " WHERE v_expire_date IS NOT NULL AND v_expire_date > ?",
            nonvip: " WHERE v_expire_date IS NULL OR v_expire_date <= ?",
            trusted: " WHERE trusted = 'yes'",
            untrusted: " WHERE trusted = 'try'"
          };

          if (target === 'single') {
            // 检查用户是否存在
            const existingUser = await DB
              .prepare('SELECT * FROM user WHERE username = ?')
              .bind(username)
              .first();
            
            if (!existingUser) {
              return resJson({ code: 404, msg: '用户不存在' }, 404);
            }
            
            // 插入消息
            const result = await DB
              .prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
              .bind(username, content, now)
              .run();
            
            if (result.success) {
              await notifyAdmin('用户私信', `有用户向 ${username} 发送了私信：${content}`);
              // 仅「客服→用户」的回复镜像到 Supabase（用户→客服由前端直接写，thread 用真实用户名）
              if (!['admin', 'immmor'].includes(username)) {
                await supabaseInsert(env, 'support_messages', { username, from_role: 'agent', content, is_read: false });
              }
              return resJson({
                code: 200,
                msg: '发送成功',
                data: {
                  username,
                  content
                }
              });
            } else {
              return resJson({ code: 500, msg: '发送失败，请重试' }, 500);
            }
          } else {
            const where = targetSql[target];
            if (!where && target !== 'all') {
              return resJson({ code: 400, msg: '无效的发送目标' }, 400);
            }

            const query = 'SELECT username FROM user' + where;
            const stmt = where.includes('?') ? DB.prepare(query).bind(now) : DB.prepare(query);
            const users = await stmt.all();

            if (!users.results || users.results.length === 0) {
              return resJson({ code: 404, msg: '暂无符合条件的用户' }, 404);
            }

            const BATCH_SIZE = 30;
            let totalInserted = 0;

            for (let i = 0; i < users.results.length; i += BATCH_SIZE) {
              const batch = users.results.slice(i, i + BATCH_SIZE);
              const placeholders = batch.map(() => '(?, ?, ?, 0)').join(', ');
              const values = batch.flatMap(user => [user.username, content, now]);

              await DB
                .prepare(`INSERT INTO messages (username, content, created_at, is_read) VALUES ${placeholders}`)
                .bind(...values)
                .run();

              totalInserted += batch.length;
            }

            await notifyAdmin('群发消息', `向 ${target} 群发了消息（${totalInserted}人）：${content}`);
            return resJson({ code: 200, msg: '发送成功', data: { total: totalInserted, content, target } });
          }
        } catch (err) {
          console.error('发送消息错误:', err);
          return resJson({ code: 500, msg: '发送失败', error: err.message }, 500);
        }
      }

      // ========== 获取用户消息接口 ==========
      if (path === '/api/messages' && request.method === 'GET') {
        try {
          const username = url.searchParams.get('username');
          const all = url.searchParams.get('all');
          
          if (!username) {
            return resJson({ code: 400, msg: '请传入username参数' }, 400);
          }

          let messages;
          
          if (all === 'true') {
            const targetUser = url.searchParams.get('targetUser');
            if (targetUser) {
              messages = await DB
                .prepare('SELECT id, username, content, created_at, is_read, ref_type, ref_id FROM messages WHERE username = ? ORDER BY created_at DESC LIMIT 100')
                .bind(targetUser)
                .all();
              } else {
                messages = await DB
                .prepare('SELECT id, username, content, created_at, is_read, ref_type, ref_id FROM messages ORDER BY created_at DESC LIMIT 100')
                .all();
              }
              } else {
              messages = await DB
                .prepare('SELECT id, username, content, created_at, is_read, ref_type, ref_id FROM messages WHERE username = ? ORDER BY created_at DESC LIMIT 50')
                .bind(username)
                .all();
              }
          
              const list = messages.results || [];
              return resJson({
              code: 200,
              msg: '查询成功',
              data: {
                messages: list,
                unreadCount: list.filter(m => !m.is_read).length
              }
              });
        } catch (err) {
          console.error('获取消息错误:', err);
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      if (path === '/api/messages' && request.method === 'DELETE') {
        try {
          const params = await request.json();
          const { messageId } = params;
          
          if (!messageId) {
            return resJson({ code: 400, msg: '缺少必要参数' }, 400);
          }
          
          const result = await DB
            .prepare('DELETE FROM messages WHERE id = ?')
            .bind(messageId)
            .run();
          
          if (result.success) {
            return resJson({ code: 200, msg: '删除成功' });
          } else {
            return resJson({ code: 500, msg: '删除失败' }, 500);
          }
        } catch (err) {
          console.error('删除消息错误:', err);
          return resJson({ code: 500, msg: '删除失败', error: err.message }, 500);
        }
      }

      // ========== 标记消息为已读接口（单条/全部合并） ==========
      // messageId 存在 → 标记单条；缺省 → 标记该用户全部未读
      if (path === '/api/messages/read' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { messageId, username } = params;

          if (!username) {
            return resJson({ code: 400, msg: '缺少必要参数' }, 400);
          }

          let result;
          if (messageId) {
            result = await DB
              .prepare('UPDATE messages SET is_read = 1 WHERE id = ? AND username = ?')
              .bind(messageId, username)
              .run();
          } else {
            result = await DB
              .prepare('UPDATE messages SET is_read = 1 WHERE username = ? AND is_read = 0')
              .bind(username)
              .run();
          }

          if (result.success) {
            return resJson({
              code: 200,
              msg: messageId ? '标记成功' : '已全部标记为已读',
              data: { changed: result.meta?.changes || 0 }
            });
          } else {
            return resJson({ code: 500, msg: '标记失败' }, 500);
          }
        } catch (err) {
          console.error('标记消息错误:', err);
          return resJson({ code: 500, msg: '标记失败', error: err.message }, 500);
        }
      }

      // ========== 获取订阅链接配置 ==========
      if (path === '/api/link/config' && request.method === 'GET') {
        try {
          const links = await DB
            .prepare('SELECT key, value FROM link WHERE key IN (?, ?, ?, ?, ?, ?)')
            .bind('clash_monthly', 'v2ray_monthly', 'clash_yearly', 'v2ray_yearly', 'clash_traffic', 'v2ray_traffic')
            .all();
          
          const config = {};
          links.results.forEach(row => {
            config[row.key] = row.value;
          });
          
          return resJson({
            code: 200,
            data: config
          });
        } catch (err) {
          console.error('获取链接配置错误:', err);
          return resJson({ code: 500, msg: '获取失败', error: err.message }, 500);
        }
      }

      // ========== 更新订阅链接配置 ==========
      if (path === '/api/link/update' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { key, value } = params;

          if (!key || !value) {
            return resJson({ code: 400, msg: '缺少必要参数' }, 400);
          }

          const now = new Date().toISOString().slice(0, 19).replace('T', ' ');

          const result = await DB
            .prepare('UPDATE link SET value = ?, updated_at = ? WHERE key = ?')
            .bind(value, now, key)
            .run();

          if (result.success && result.meta.changes > 0) {
            return resJson({ code: 200, msg: '更新成功' });
          }

          // 不存在则插入（upsert），便于新增 clash_traffic / v2ray_traffic 等配置项
          const ins = await DB
            .prepare('INSERT INTO link (key, value, updated_at) VALUES (?, ?, ?)')
            .bind(key, value, now)
            .run();
          if (ins.success) {
            return resJson({ code: 200, msg: '创建成功' });
          }
          return resJson({ code: 500, msg: '更新失败' }, 500);
        } catch (err) {
          console.error('更新链接配置错误:', err);
          return resJson({ code: 500, msg: '更新失败', error: err.message }, 500);
        }
      }

      // ========== 获取价格计划 ==========
      if (path === '/api/price-plan' && request.method === 'GET') {
        try {
          const rows = await DB.prepare('SELECT key, value FROM link WHERE key LIKE ?').bind('price_%').all();
          const plan = {};
          rows.results.forEach(r => plan[r.key.replace('price_', '')] = parseFloat(r.value) || 0);
          return resJson({ code: 200, data: plan });
        } catch (err) {
          return resJson({ code: 500, msg: '获取失败', error: err.message }, 500);
        }
      }

      // ========== 更新价格计划 ==========
      if (path === '/api/price-plan/update' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { monthly_original, monthly_discount, annual_original, annual_discount, savings } = params;
          const now = new Date().toISOString().slice(0, 19).replace('T', ' ');
          const prices = { monthly_original, monthly_discount, annual_original, annual_discount, savings };
          for (const [key, value] of Object.entries(prices)) {
            if (value !== undefined) {
              await DB.prepare('INSERT OR REPLACE INTO link (key, value, updated_at) VALUES (?, ?, ?)')
                .bind(`price_${key}`, String(value), now).run();
            }
          }
          return resJson({ code: 200, msg: '更新成功' });
        } catch (err) {
          return resJson({ code: 500, msg: '更新失败', error: err.message }, 500);
        }
      }

      // ========== 检测单个用户Clash链接 ==========
      if (path === '/api/clash-link' && request.method === 'GET') {
        const username = url.searchParams.get('username');
        if (!username) return resJson({ code: 400, msg: '缺少username参数' }, 400);
        const user = await DB.prepare('SELECT username, v_link_clash FROM user WHERE username = ?').bind(username).first();
        if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
        if (!user.v_link_clash) return resJson({ code: 400, msg: '该用户无Clash链接' }, 400);
        try {
          const res = await fetch(user.v_link_clash);
          const info = res.headers.get('subscription-userinfo');
          return resJson({ code: 200, data: { username, link: user.v_link_clash, subscription_userinfo: info, ok: res.ok, status: res.status } });
        } catch (err) {
          return resJson({ code: 200, data: { username, link: user.v_link_clash, error: err.message } });
        }
      }

      // ========== 检测所有用户Clash链接 ==========
      if (path === '/api/clash-links' && request.method === 'GET') {
        const users = await DB.prepare('SELECT username, v_link_clash FROM user WHERE v_link_clash IS NOT NULL AND v_link_clash != ""').all();
        const results = [];
        for (const u of users.results || []) {
          if (!u.v_link_clash) continue;
          try {
            const res = await fetch(u.v_link_clash);
            const info = res.headers.get('subscription-userinfo');
            results.push({ username: u.username, link: u.v_link_clash, subscription_userinfo: info, ok: res.ok, status: res.status });
          } catch (err) {
            results.push({ username: u.username, link: u.v_link_clash, error: err.message });
          }
        }
        return resJson({ code: 200, data: results });
      }

      // ========== 获取所有节点链接 ==========
      if (path === '/api/links' && request.method === 'GET') {
        try {
          const links = await DB.prepare("SELECT * FROM link WHERE key LIKE 'node%' ORDER BY id DESC").all();
          return resJson({ code: 200, msg: '查询成功', data: links.results || [] });
        } catch (err) {
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      // ========== 添加或更新节点链接 ==========
      if (path === '/api/links' && request.method === 'POST') {
        try {
          const { key, value } = await request.json();
          if (!key || value === undefined) {
            return resJson({ code: 400, msg: '缺少key或value参数' }, 400);
          }
          const existing = await DB.prepare('SELECT * FROM link WHERE key = ?').bind(key).first();
          if (existing) {
            await DB.prepare('UPDATE link SET value = ?, updated_at = ? WHERE key = ?').bind(value, new Date().toISOString().slice(0, 19).replace('T', ' '), key).run();
          } else {
            await DB.prepare('INSERT INTO link (key, value) VALUES (?, ?)').bind(key, value).run();
          }
          return resJson({ code: 200, msg: '保存成功' });
        } catch (err) {
          return resJson({ code: 500, msg: '保存失败', error: err.message }, 500);
        }
      }

      // ========== 删除节点链接 ==========
      if (path === '/api/links' && request.method === 'DELETE') {
        try {
          const { key } = await request.json();
          if (!key) return resJson({ code: 400, msg: '缺少key参数' }, 400);
          await DB.prepare('DELETE FROM link WHERE key = ?').bind(key).run();
          return resJson({ code: 200, msg: '删除成功' });
        } catch (err) {
          return resJson({ code: 500, msg: '删除失败', error: err.message }, 500);
        }
      }

      // ========== node 表接口 ==========
      if (path === '/api/node' && request.method === 'GET') {
        try {
          const nodes = await DB.prepare('SELECT * FROM node ORDER BY id DESC').all();
          return resJson({ code: 200, data: nodes.results || [] });
        } catch (err) {
          return resJson({ code: 500, msg: '查询失败', error: err.message }, 500);
        }
      }

      if (path === '/api/node' && request.method === 'POST') {
        try {
          const { email, password, type, clash_link, v2ray_link, expire_date } = await request.json();
          if (!email || !password || !type || !clash_link || !v2ray_link) {
            return resJson({ code: 400, msg: '缺少必要参数' }, 400);
          }
          const now = new Date().toISOString().slice(0, 19).replace('T', ' ');
          await DB.prepare('INSERT INTO node (email, password, type, clash_link, v2ray_link, expire_date, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
            .bind(email, password, type, clash_link, v2ray_link, expire_date || '', now, now).run();
          return resJson({ code: 200, msg: '添加成功' });
        } catch (err) {
          return resJson({ code: 500, msg: '添加失败', error: err.message }, 500);
        }
      }

      if (path === '/api/node' && request.method === 'PUT') {
        try {
          const { id, email, password, type, clash_link, v2ray_link, expire_date } = await request.json();
          if (!id) return resJson({ code: 400, msg: '缺少id参数' }, 400);
          const now = new Date().toISOString().slice(0, 19).replace('T', ' ');
          await DB.prepare('UPDATE node SET email = ?, password = ?, type = ?, clash_link = ?, v2ray_link = ?, expire_date = ?, updated_at = ? WHERE id = ?')
            .bind(email, password, type, clash_link, v2ray_link, expire_date || '', now, id).run();
          return resJson({ code: 200, msg: '更新成功' });
        } catch (err) {
          return resJson({ code: 500, msg: '更新失败', error: err.message }, 500);
        }
      }

      if (path === '/api/node' && request.method === 'DELETE') {
        try {
          const { id } = await request.json();
          if (!id) return resJson({ code: 400, msg: '缺少id参数' }, 400);
          await DB.prepare('DELETE FROM node WHERE id = ?').bind(id).run();
          return resJson({ code: 200, msg: '删除成功' });
        } catch (err) {
          return resJson({ code: 500, msg: '删除失败', error: err.message }, 500);
        }
      }

      // ========== 世界杯竞猜：获取比赛列表 ==========
      if (path === '/api/football/match' && request.method === 'GET') {
        try {
          const row = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('fb_match').first();
          const matches = row?.value ? JSON.parse(row.value) : [];
          return resJson({ success: true, matches });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 世界杯竞猜：下注 ==========
      if (path === '/api/football/bet' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { username, password, choice, amount, matchId } = params;

          if (!username || !choice || !amount || matchId === undefined) {
            return resJson({ success: false, message: '参数不完整' }, 400);
          }
          if (!['a', 'draw', 'b'].includes(choice)) {
            return resJson({ success: false, message: '无效的选择' }, 400);
          }
          if (amount < 1) return resJson({ success: false, message: '下注金额至少1元' }, 400);

          // 验证用户是否存在
          const user = await DB.prepare('SELECT rowid, username, balance FROM user WHERE username = ?')
            .bind(username).first();
          if (!user) return resJson({ success: false, message: '请先登录' }, 401);

          // 查找指定比赛
          const fbRow = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('fb_match').first();
          const matches = fbRow?.value ? JSON.parse(fbRow.value) : [];
          const matchData = matches.find(m => m.id == matchId);
          if (!matchData) return resJson({ success: false, message: '比赛不存在' }, 404);
          if (matchData.status !== 'open') return resJson({ success: false, message: '该比赛不在下注时间' }, 400);

          // 获取赔率
          const oddsMap = { a: 'oddsA', draw: 'oddsDraw', b: 'oddsB' };
          const odds = parseFloat(matchData[oddsMap[choice]] || '1');

          // 检查余额
          const amt = parseFloat(amount);
          if (user.balance < amt) return resJson({ success: false, message: '余额不足' }, 400);

          // 扣款 + 记录下注
          await DB.prepare('UPDATE user SET balance = balance - ? WHERE username = ?').bind(amt, username).run();

          const now = new Date().toISOString().slice(0, 19).replace('T', ' ');
          await DB.prepare('INSERT INTO football_bet (username, match_id, choice, amount, odds, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)')
            .bind(username, matchId, choice, amt, odds, 'pending', now).run();

          return resJson({ success: true, message: `下注成功！${matchData.teamA} vs ${matchData.teamB} - ${fbChoiceLabel(matchData, choice)}，金额：${amount}，赔率：${odds}x` });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 世界杯竞猜：获取我的下注记录 ==========
      if (path === '/api/football/history' && request.method === 'POST') {
        try {
          const { username, password, all } = await request.json();
          if (!username) return resJson({ success: false, message: '请先登录' }, 401);

          const user = await DB.prepare('SELECT rowid FROM user WHERE username = ?')
            .bind(username).first();
          if (!user) return resJson({ success: false, message: '请先登录' }, 401);

          // 管理后台显式传 all=true 时查看全部，前台只返回当前用户记录
          let bets;
          if (all && username === 'immmor') {
            bets = await DB.prepare('SELECT * FROM football_bet ORDER BY id DESC LIMIT 200').all();
          } else {
            bets = await DB.prepare('SELECT * FROM football_bet WHERE username = ? ORDER BY id DESC LIMIT 50')
              .bind(username).all();
          }

          // 附带比赛信息
          const fbRow = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('fb_match').first();
          const allMatches = fbRow?.value ? JSON.parse(fbRow.value) : [];
          const matchMap = {};
          allMatches.forEach(m => { matchMap[m.id] = m; });

          const enrichedBets = (bets.results || []).map(b => ({
            ...b,
            matchInfo: matchMap[b.match_id] || null
          }));

          return resJson({ success: true, bets: enrichedBets });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 世界杯竞猜：管理员设置结果（开奖） ==========
      if (path === '/api/football/settle' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { username, password, result, matchId } = params;
          if (username !== 'immmor') return resJson({ success: false, message: '无权限' }, 403);
          if (!['a', 'draw', 'b'].includes(result)) return resJson({ success: false, message: '无效的结果' }, 400);
          if (matchId === undefined) return resJson({ success: false, message: '缺少 matchId' }, 400);

          // 读取并更新指定比赛
          const fbRow = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('fb_match').first();
          let matches = fbRow?.value ? JSON.parse(fbRow.value) : [];
          const idx = matches.findIndex(m => m.id == matchId);
          if (idx === -1) return resJson({ success: false, message: '比赛不存在' }, 404);

          matches[idx].status = 'settled';
          matches[idx].result = result;
          const now = new Date().toISOString().slice(0, 19).replace('T', ' ');
          await DB.prepare('UPDATE link SET value = ? WHERE key = ?')
            .bind(JSON.stringify(matches), 'fb_match').run();

          // 处理该比赛的 pending 下注
          const pendingBets = await DB.prepare("SELECT * FROM football_bet WHERE status = 'pending' AND match_id = ?")
            .bind(matchId).all();
          let totalPayout = 0;
          let winCount = 0;

          for (const bet of pendingBets.results || []) {
            const isWin = bet.choice === result;
            const payout = isWin ? parseFloat((bet.amount * bet.odds).toFixed(2)) : 0;
            const newStatus = isWin ? 'win' : 'lose';

            await DB.prepare('UPDATE football_bet SET status = ?, payout = ? WHERE id = ?')
              .bind(newStatus, payout, bet.id).run();

            if (isWin) {
              await DB.prepare('UPDATE user SET balance = balance + ?, game_winnings = COALESCE(game_winnings, 0) + ? WHERE username = ?')
                .bind(payout, payout, bet.username).run();
              totalPayout += payout;
              winCount++;

              await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
                .bind(bet.username, nt({
                  cn: `🎉 世界杯竞猜中奖！${matches[idx].teamA} vs ${matches[idx].teamB} - 您猜对了，获得 ¥${payout} 奖励`,
                  en: `🎉 World Cup bet won! ${matches[idx].teamA} vs ${matches[idx].teamB} - You guessed correctly and won ¥${payout}`,
                  jp: `🎉 ワールドカップ予想的中！${matches[idx].teamA} vs ${matches[idx].teamB} - 正解で ¥${payout} を獲得`,
                  kr: `🎉 월드컵 베팅 당첨! ${matches[idx].teamA} vs ${matches[idx].teamB} - 맞춰서 ¥${payout} 획득`,
                  es: `🎉 ¡Apuesta del Mundial ganada! ${matches[idx].teamA} vs ${matches[idx].teamB} - Acertaste y ganaste ¥${payout}`,
                  vi: `🎉 Dự đoán World Cup trúng thưởng! ${matches[idx].teamA} vs ${matches[idx].teamB} - Bạn đoán đúng và nhận được ¥${payout}`,
                  ar: `🎉 ربح الرهان على كأس العالم! ${matches[idx].teamA} vs ${matches[idx].teamB} - خمنت بشكل صحيح وفزت بـ ¥${payout}`,
                  ru: `🎉 Ставка на ЧМ выиграна! ${matches[idx].teamA} vs ${matches[idx].teamB} - Вы угадали и получили ¥${payout}`
                }), now).run();
            }
          }

          const resultLabel = fbChoiceLabel(matches[idx], result);
          await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
            .bind('immmor', `⚽ 竞猜开奖！${matches[idx].teamA} vs ${matches[idx].teamB} → 结果：${resultLabel}，派奖 ¥${totalPayout}，中奖 ${winCount} 人`, now).run();
            await notifyAdmin('竞猜开奖', `⚽ 竞猜开奖！${matches[idx].teamA} vs ${matches[idx].teamB} → 结果：${resultLabel}，派奖 ¥${totalPayout}，中奖 ${winCount} 人`);

          return resJson({
            success: true,
            message: `开奖完成！${matches[idx].teamA} vs ${matches[idx].teamB} 结果：${resultLabel}，中奖 ${winCount} 人，总派奖 ¥${totalPayout}`
          });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 世界杯竞猜：管理员重置比赛（新一轮） ==========
      if (path === '/api/football/reset' && request.method === 'POST') {
        try {
          const { username, password, matchId } = await request.json();
          if (username !== 'immmor') return resJson({ success: false, message: '无权限' }, 403);
          if (matchId === undefined) return resJson({ success: false, message: '缺少 matchId' }, 400);

          const fbRow = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('fb_match').first();
          let matches = fbRow?.value ? JSON.parse(fbRow.value) : [];
          const idx = matches.findIndex(m => m.id == matchId);
          if (idx === -1) return resJson({ success: false, message: '比赛不存在' }, 404);

          matches[idx].status = 'open';
          matches[idx].result = '';
          matches[idx].score = '';
          await DB.prepare('UPDATE link SET value = ? WHERE key = ?')
            .bind(JSON.stringify(matches), 'fb_match').run();

          return resJson({ success: true, message: `${matches[idx].teamA} vs ${matches[idx].teamB} 已重置` });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 游戏中心：幸运转盘 ==========
      if (path === '/api/game/wheel' && request.method === 'POST') {
        try {
          const { username } = await request.json();
          if (!username) return resJson({ success: false, message: '请先登录' }, 401);

          const user = await DB.prepare('SELECT rowid, username, balance FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ success: false, message: '用户不存在' }, 404);

          const cost = 10;
          if (user.balance < cost) return resJson({ success: false, message: '余额不足' }, 400);

          const prizes = [3, 5, 5, 10, 10, 20, 50, 200];
          // 权重：高频小奖(¥3/¥5)占多数，回本(¥10+)约30%，¥200仍仅1% —— 手感"常中、大奖稀有"
          const weights = [0.30, 0.22, 0.18, 0.14, 0.09, 0.04, 0.02, 0.01];
          // 保底：连续只中最低奖(¥3)达6次，轻微抬升大奖权重，缓解连败劝退
          try {
            const wb = await DB.prepare("SELECT prize FROM game_bet WHERE username = ? AND game_type = 'wheel' ORDER BY id DESC LIMIT 8").bind(username).all();
            let dry = 0;
            for (const r of (wb.results || [])) { if ((r.prize || 0) <= prizes[0]) dry++; else break; }
            if (dry >= 6) weights[weights.length - 1] = Math.min(0.05, weights[weights.length - 1] + 0.04);
          } catch (e) {}
          let r = Math.random();
          let prizeIndex = 0;
          for (let i = 0; i < weights.length; i++) {
            r -= weights[i];
            if (r <= 0) { prizeIndex = i; break; }
          }
          const prize = prizes[prizeIndex];
          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');

          await DB.prepare('UPDATE user SET balance = balance - ? + ?, game_winnings = COALESCE(game_winnings, 0) + ? WHERE username = ?').bind(cost, prize, prize, username).run();
          await DB.prepare('INSERT INTO game_bet (username, game_type, cost, prize, result, created_at) VALUES (?, ?, ?, ?, ?, ?)')
            .bind(username, 'wheel', cost, prize, `¥${prize}`, now).run();
          ctx.waitUntil(notifyAdmin('游戏中心购买', `用户 ${username} 购买幸运转盘，花费 ¥${cost}，中奖 ¥${prize}`));

          return resJson({ success: true, prize, balance: user.balance - cost + prize });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 游戏中心：摇摇机 ==========
      if (path === '/api/game/slot' && request.method === 'POST') {
        try {
          const { username } = await request.json();
          if (!username) return resJson({ success: false, message: '请先登录' }, 401);

          const user = await DB.prepare('SELECT rowid, username, balance FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ success: false, message: '用户不存在' }, 404);

          const cost = 20;
          if (user.balance < cost) return resJson({ success: false, message: '余额不足' }, 400);

          const symbols = ['🍒', '🍊', '🍋', '⭐', '💎', '7️⃣', '🔔'];
          const s1 = symbols[Math.floor(Math.random() * 7)];
          const s2 = symbols[Math.floor(Math.random() * 7)];
          const s3 = symbols[Math.floor(Math.random() * 7)];
          let prize = 0;

          if (s1 === s2 && s2 === s3) {
            if (s1 === '7️⃣') prize = 200;
            else if (s1 === '💎') prize = 100;
            else if (s1 === '⭐') prize = 50;
            else prize = 30;
          } else if (s1 === s2 || s2 === s3 || s1 === s3) {
            const pairSymbol = s1 === s2 ? s1 : (s2 === s3 ? s2 : s1);
            if (pairSymbol === '7️⃣') prize = 100;
            else if (pairSymbol === '💎') prize = 50;
            else if (pairSymbol === '⭐') prize = 25;
            else prize = 15;
          } else {
            prize = 5; // 三符号全不同：安慰奖，避免空转劝退（中奖率→100%）
          }

          const resultStr = (s1 === s2 && s2 === s3) ? `${s1}${s2}${s3}` : `${s1} ${s2} ${s3}`;
          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');

          await DB.prepare('UPDATE user SET balance = balance - ? + ?, game_winnings = COALESCE(game_winnings, 0) + ? WHERE username = ?').bind(cost, prize, prize, username).run();
          await DB.prepare('INSERT INTO game_bet (username, game_type, cost, prize, result, created_at) VALUES (?, ?, ?, ?, ?, ?)')
            .bind(username, 'slot', cost, prize, resultStr, now).run();
          ctx.waitUntil(notifyAdmin('游戏中心购买', `用户 ${username} 购买摇摇机，花费 ¥${cost}，中奖 ¥${prize}`));

          return resJson({ success: true, prize, symbols: [s1, s2, s3], balance: user.balance - cost + prize });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 游戏中心：刮刮乐 ==========
      if (path === '/api/game/scratch' && request.method === 'POST') {
        try {
          const { username } = await request.json();
          if (!username) return resJson({ success: false, message: '请先登录' }, 401);

          const user = await DB.prepare('SELECT rowid, username, balance FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ success: false, message: '用户不存在' }, 404);

          const cost = 15;
          if (user.balance < cost) return resJson({ success: false, message: '余额不足' }, 400);

          const prizes = [5, 10, 20, 50, 100, 200];
          // 权重：¥5/¥10 占多数，¥20 约13%，大奖稀有 —— 手感"常中、厚度更好"
          const weights = [0.55, 0.28, 0.13, 0.03, 0.006, 0.004];
          // 保底：连续只中最低奖(¥5)达6次，轻微抬升大奖权重，缓解连败劝退
          try {
            const sb = await DB.prepare("SELECT prize FROM game_bet WHERE username = ? AND game_type = 'scratch' ORDER BY id DESC LIMIT 8").bind(username).all();
            let dry = 0;
            for (const r of (sb.results || [])) { if ((r.prize || 0) <= prizes[0]) dry++; else break; }
            if (dry >= 6) weights[weights.length - 1] = Math.min(0.02, weights[weights.length - 1] + 0.01);
          } catch (e) {}
          let random = Math.random();
          let prize = 0;
          for (let i = 0; i < prizes.length; i++) {
            random -= weights[i];
            if (random <= 0) { prize = prizes[i]; break; }
          }

          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');

          await DB.prepare('UPDATE user SET balance = balance - ? + ?, game_winnings = COALESCE(game_winnings, 0) + ? WHERE username = ?').bind(cost, prize, prize, username).run();
          await DB.prepare('INSERT INTO game_bet (username, game_type, cost, prize, result, created_at) VALUES (?, ?, ?, ?, ?, ?)')
            .bind(username, 'scratch', cost, prize, `¥${prize}`, now).run();
          ctx.waitUntil(notifyAdmin('游戏中心购买', `用户 ${username} 购买刮刮乐，花费 ¥${cost}，中奖 ¥${prize}`));

          return resJson({ success: true, prize, balance: user.balance - cost + prize });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 游戏中心：获取游戏历史记录 ==========
      if (path === '/api/game/history' && request.method === 'POST') {
        try {
          const { username, gameType, all } = await request.json();
          if (!username) return resJson({ success: false, message: '请先登录' }, 401);

          const user = await DB.prepare('SELECT rowid FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ success: false, message: '用户不存在' }, 404);

          let query = 'SELECT * FROM game_bet';
          let params = [];
          if (all) {
            if (gameType) {
              query = 'SELECT * FROM game_bet WHERE game_type = ? ORDER BY id DESC LIMIT 100';
              params = [gameType];
            } else {
              query = 'SELECT * FROM game_bet ORDER BY id DESC LIMIT 100';
            }
          } else {
            if (gameType) {
              query = 'SELECT * FROM game_bet WHERE username = ? AND game_type = ? ORDER BY id DESC LIMIT 50';
              params = [username, gameType];
            } else {
              query = 'SELECT * FROM game_bet WHERE username = ? ORDER BY id DESC LIMIT 50';
              params = [username];
            }
          }

          const result = await DB.prepare(query).bind(...params).all();
          return resJson({ success: true, history: result.results || [] });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 游戏中心：预测未来（无庄家彩池）==========

      // 获取话题列表（前端用）
      if (path === '/api/predict/list' && request.method === 'GET') {
        try {
          const row = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('predict_topics').first();
          const topics = row?.value ? JSON.parse(row.value) : [];
          // 从 game_bet 实时聚合各选项奖池与人数
          const bets = await DB.prepare("SELECT result, cost FROM game_bet WHERE game_type='predict'").all();
          const poolMap = {};
          const bettorMap = {};
          for (const b of (bets.results || [])) {
            let parsed;
            try { parsed = JSON.parse(b.result || '{}'); } catch (e) { continue; }
            const tid = String(parsed.topic_id);
            const oi = parsed.option_index;
            const cost = b.cost || 0;
            if (!poolMap[tid]) poolMap[tid] = {};
            if (!bettorMap[tid]) bettorMap[tid] = {};
            poolMap[tid][oi] = (poolMap[tid][oi] || 0) + cost;
            bettorMap[tid][oi] = (bettorMap[tid][oi] || 0) + 1;
          }
          for (const t of topics) {
            const optLen = (t.options || []).length;
            // 统一字段：pools 为实时聚合奖池，覆盖存储中的占位值
            t.pools = Array.from({ length: optLen }, (_, i) => poolMap[String(t.id)]?.[i] || 0);
            t.bettors = Array.from({ length: optLen }, (_, i) => bettorMap[String(t.id)]?.[i] || 0);
            t.pool = t.pools.reduce((a, b) => a + b, 0);
            delete t.option_pools;
            delete t.option_bettors;
          }
          return resJson({ success: true, topics });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // 下注
      if (path === '/api/predict/bet' && request.method === 'POST') {
        try {
          const { username, topicId, optionIndex, optionName, question, amount } = await request.json();
          if (!username) return resJson({ success: false, message: t({ cn:'请先登录', en:'Please log in first', jp:'先にログインしてください', kr:'먼저 로그인해 주세요', es:'Inicia sesión primero', vi:'Vui lòng đăng nhập', ar:'يرجى تسجيل الدخول أولاً', ru:'Сначала войдите в систему' }) }, 401);
          if (amount == null || amount <= 0) return resJson({ success: false, message: t({ cn:'金额无效', en:'Invalid amount', jp:'金額が無効です', kr:'금액이 유효하지 않습니다', es:'Monto inválido', vi:'Số tiền không hợp lệ', ar:'مبلغ غير صالح', ru:'Неверная сумма' }) }, 400);

          const user = await DB.prepare('SELECT rowid, username, balance FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ success: false, message: t({ cn:'用户不存在', en:'User not found', jp:'ユーザーが見つかりません', kr:'사용자를 찾을 수 없습니다', es:'Usuario no encontrado', vi:'Không tìm thấy người dùng', ar:'المستخدم غير موجود', ru:'Пользователь не найден' }) }, 404);
          if (user.balance < amount) return resJson({ success: false, message: t({ cn:'余额不足', en:'Insufficient balance', jp:'残高が不足しています', kr:'잔액이 부족합니다', es:'Saldo insuficiente', vi:'Số dư không đủ', ar:'الرصيد غير كافٍ', ru:'Недостаточно средств' }) }, 400);

          // 检查话题是否存在且有效
          const topicRow = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('predict_topics').first();
          const topics = topicRow?.value ? JSON.parse(topicRow.value) : [];
          const topic = topics.find(t => t.id == topicId);
          if (!topic) return resJson({ success: false, message: t({ cn:'话题不存在', en:'Topic not found', jp:'トピックが見つかりません', kr:'주제를 찾을 수 없습니다', es:'Tema no encontrado', vi:'Không tìm thấy chủ đề', ar:'الموضوع غير موجود', ru:'Тема не найдена' }) }, 404);
          if (topic.status !== 'active') return resJson({ success: false, message: t({ cn:'该话题已截止', en:'This topic has closed', jp:'このトピックは締め切りました', kr:'이 주제는 마감되었습니다', es:'Este tema ha finalizado', vi:'Chủ đề này đã kết thúc', ar:'انتهى هذا الموضوع', ru:'Эта тема закрыта' }) }, 400);

          const result = JSON.stringify({ topic_id: topicId, option_index: optionIndex, option_name: optionName || '', question: question || '' });
          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');

          await DB.prepare('UPDATE user SET balance = balance - ? WHERE username = ?').bind(amount, username).run();
          await DB.prepare('INSERT INTO game_bet (username, game_type, cost, prize, result, created_at) VALUES (?, ?, ?, ?, ?, ?)')
            .bind(username, 'predict', amount, 0, result, now).run();

          return resJson({ success: true, balance: user.balance - amount });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 预测管理 API ==========

      // 管理端获取话题列表
      if (path === '/api/predict/admin/list' && request.method === 'POST') {
        try {
          const row = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('predict_topics').first();
          const topics = row?.value ? JSON.parse(row.value) : [];
          // 统计每个话题的下注人数与真实奖池（在 JS 侧聚合，规避 D1 json_extract 数字/字符串类型不匹配）
          const bets = await DB.prepare("SELECT result, cost FROM game_bet WHERE game_type='predict'").all();
          const poolMap = {};
          const bettorMap = {};
          for (const b of (bets.results || [])) {
            let parsed;
            try { parsed = JSON.parse(b.result || '{}'); } catch (e) { continue; }
            const tid = String(parsed.topic_id);
            const cost = b.cost || 0;
            if (!poolMap[tid]) poolMap[tid] = 0;
            if (!bettorMap[tid]) bettorMap[tid] = new Set();
            poolMap[tid] += cost;
            bettorMap[tid].add(parsed.username || b.username);
          }
          for (const t of topics) {
            const tid = String(t.id);
            t.total_pool = poolMap[tid] || 0;
            t.bettor_count = bettorMap[tid] ? bettorMap[tid].size : 0;
            // 归一化 options 为数组（兼容多语言对象 / 旧字符串 / 多种字段名）
            const rawOpts = t.options ?? t.option_pools ?? t.choices ?? t.option_list;
            let opts;
            if (Array.isArray(rawOpts)) {
              opts = rawOpts.map(s => (s && typeof s === 'object') ? s : String(s ?? '').trim()).filter(Boolean);
            } else if (typeof rawOpts === 'string') {
              opts = rawOpts.split(/[,\n]/).map(s => s.trim()).filter(Boolean);
            } else {
              opts = [];
            }
            t.options = opts;
            // 统一 pools 字段：实时聚合奖池覆盖存储占位值，长度与 options 对齐
            if (!Array.isArray(t.pools) || t.pools.length !== opts.length) {
              t.pools = opts.map((_, i) => poolMap[tid]?.[i] || 0);
            }
            delete t.option_pools;
            delete t.option_bettors;
            if (!('pools' in t)) t.pools = opts.map(() => 0);
          }
          // 持久化迁移：把旧的 option_pools/pool 字段统一为 options/pools
          await DB.prepare('UPDATE link SET value = ? WHERE key = ?')
            .bind(JSON.stringify(topics), 'predict_topics').run();
          return resJson({ success: true, topics });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // 管理端获取预测投注记录
      if (path === '/api/predict/admin/bets' && request.method === 'POST') {
        try {
          const { topicId } = await request.json();
          let bets;
          if (topicId != null) {
            bets = await DB.prepare("SELECT rowid, username, cost, prize, result, created_at FROM game_bet WHERE game_type='predict' AND json_extract(result, '$.topic_id') = ? ORDER BY created_at DESC")
              .bind(String(topicId)).all();
          } else {
            bets = await DB.prepare("SELECT rowid, username, cost, prize, result, created_at FROM game_bet WHERE game_type='predict' ORDER BY created_at DESC LIMIT 200")
              .all();
          }
          return resJson({ success: true, bets: bets.results || [] });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // 管理端修改预测投注记录（多语言问题/选项快照、奖金）
      if (path === '/api/predict/admin/bet-update' && request.method === 'POST') {
        try {
          const { id, question, option_name, prize } = await request.json();
          if (!id) return resJson({ success: false, message: '缺少记录ID' }, 400);
          const row = await DB.prepare('SELECT result FROM game_bet WHERE id = ? AND game_type = ?').bind(id, 'predict').first();
          if (!row) return resJson({ success: false, message: '记录不存在' }, 404);
          let result;
          try { result = JSON.parse(row.result || '{}'); } catch (e) { result = {}; }
          if (question !== undefined) result.question = question;
          if (option_name !== undefined) result.option_name = option_name;
          if (prize !== undefined && !Number.isNaN(Number(prize))) {
            await DB.prepare('UPDATE game_bet SET prize = ?, result = ? WHERE id = ?').bind(Number(prize), JSON.stringify(result), id).run();
          } else {
            await DB.prepare('UPDATE game_bet SET result = ? WHERE id = ?').bind(JSON.stringify(result), id).run();
          }
          return resJson({ success: true });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // 创建话题
      if (path === '/api/predict/admin/create' && request.method === 'POST') {
        try {
          const { question, options, end_time } = await request.json();
          if (!question || !options || !options.length || !end_time) {
            return resJson({ success: false, message: '缺少必要参数' }, 400);
          }
          const row = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('predict_topics').first();
          const topics = row?.value ? JSON.parse(row.value) : [];
          const maxId = topics.reduce((max, t) => Math.max(max, t.id || 0), 0);
          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const topic = {
            id: maxId + 1,
            question,
            options,
            pools: options.map(() => 0),
            end_time: new Date(end_time).toISOString(),
            status: 'active',
            winner: -1,
            created_at: new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString()
          };
          topics.push(topic);
          await DB.prepare('UPDATE link SET value = ?, updated_at = ? WHERE key = ?')
            .bind(JSON.stringify(topics), now, 'predict_topics').run();
          return resJson({ success: true, topic });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // 更新话题
      if (path === '/api/predict/admin/update' && request.method === 'POST') {
        try {
          const { id, question, options, end_time, status } = await request.json();
          if (!id) return resJson({ success: false, message: '缺少话题ID' }, 400);
          const row = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('predict_topics').first();
          const topics = row?.value ? JSON.parse(row.value) : [];
          const idx = topics.findIndex(t => t.id == id);
          if (idx < 0) return resJson({ success: false, message: '话题不存在' }, 404);
          if (question !== undefined) topics[idx].question = question;
          if (options !== undefined) {
            if (topics[idx].options.length !== options.length) {
              topics[idx].pools = options.map(() => 0);
            }
            topics[idx].options = options;
          }
          if (end_time !== undefined) topics[idx].end_time = new Date(end_time).toISOString();
          if (status !== undefined) topics[idx].status = status;
          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          await DB.prepare('UPDATE link SET value = ?, updated_at = ? WHERE key = ?')
            .bind(JSON.stringify(topics), now, 'predict_topics').run();
          return resJson({ success: true, topic: topics[idx] });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // 删除话题
      if (path === '/api/predict/admin/delete' && request.method === 'POST') {
        try {
          const { id } = await request.json();
          if (!id) return resJson({ success: false, message: '缺少话题ID' }, 400);
          const row = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('predict_topics').first();
          let topics = row?.value ? JSON.parse(row.value) : [];
          topics = topics.filter(t => t.id != id);
          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          await DB.prepare('UPDATE link SET value = ?, updated_at = ? WHERE key = ?')
            .bind(JSON.stringify(topics), now, 'predict_topics').run();
          return resJson({ success: true });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // 结算话题
      if (path === '/api/predict/admin/resolve' && request.method === 'POST') {
        try {
          const { id, winner } = await request.json();
          if (id == null || winner == null) return resJson({ success: false, message: '缺少参数' }, 400);

          const row = await DB.prepare('SELECT value FROM link WHERE key = ?').bind('predict_topics').first();
          const topics = row?.value ? JSON.parse(row.value) : [];
          const idx = topics.findIndex(t => t.id == id);
          if (idx < 0) return resJson({ success: false, message: '话题不存在' }, 404);
          if (topics[idx].status === 'resolved') return resJson({ success: false, message: '该话题已结算' }, 400);

          // 计算总奖池和中奖选项奖池（JS 侧聚合，规避 D1 json_extract 数字/字符串类型不匹配）
          const allBets = await DB.prepare("SELECT id, username, cost, result FROM game_bet WHERE game_type='predict'").all();
          const bids = String(id);
          const bets = (allBets.results || []).filter(b => {
            try { return String(JSON.parse(b.result || '{}').topic_id) === bids; } catch { return false; }
          });
          const totalPool = bets.reduce((s, b) => s + Number(b.cost), 0);
          const winBets = bets.filter(b => {
            try { return Number(JSON.parse(b.result).option_index) === Number(winner); } catch { return false; }
          });
          const winPool = winBets.reduce((s, b) => s + Number(b.cost), 0);

          // 抽水 3%，赢家瓜分剩余 97%
          const FEE_RATE = 0.03;
          const fee = Math.floor(totalPool * FEE_RATE);
          const payoutPool = totalPool - fee;

          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');

          // 派奖
          for (const b of winBets) {
            const prize = winPool > 0 ? Math.floor((Number(b.cost) / winPool) * payoutPool) : 0;
            if (prize > 0 && b.username) {
              await DB.prepare('UPDATE user SET balance = balance + ? WHERE username = ?').bind(prize, b.username).run();
              await DB.prepare('UPDATE game_bet SET prize = ? WHERE id = ?').bind(prize, b.id).run();
            }
          }

          // 更新话题状态
          topics[idx].status = 'resolved';
          topics[idx].winner = winner;
          topics[idx].fee = fee;
          await DB.prepare('UPDATE link SET value = ?, updated_at = ? WHERE key = ?')
            .bind(JSON.stringify(topics), now, 'predict_topics').run();

          return resJson({ success: true, totalPool, fee, payoutPool, winPool, winCount: winBets.length });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 提现：保存收款码 ==========
      // ========== 提现：获取已保存的收款码 ==========
      if (path === '/api/withdraw/get-qr' && request.method === 'POST') {
        try {
          const { username } = await request.json();
          if (!username) return resJson({ success: false, message: '请先登录' }, 401);

          const wechatRow = await DB.prepare('SELECT value FROM link WHERE key = ?').bind(`withdraw_qr_${username}_wechat`).first();
          const alipayRow = await DB.prepare('SELECT value FROM link WHERE key = ?').bind(`withdraw_qr_${username}_alipay`).first();
          const cryptoRows = await DB.prepare('SELECT key, value FROM link WHERE key LIKE ?').bind(`withdraw_account_${username}_%`).all();
          const accounts = {};
          for (const row of cryptoRows.results || []) {
            accounts[row.key.replace(`withdraw_account_${username}_`, '')] = row.value;
          }
          return resJson({ success: true, qrCodes: { wechat: wechatRow?.value || '', alipay: alipayRow?.value || '' }, accounts });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 提现：提交提现申请 ==========
      if (path === '/api/withdraw' && request.method === 'POST') {
        try {
          const { username, amount, method, qrCode, account, email } = await request.json();
          if (!username) return resJson({ success: false, key: 'withdraw_err_login', message: '请先登录' }, 401);
          if (!amount || amount <= 0) return resJson({ success: false, key: 'withdraw_err_amount', message: '请输入有效金额' }, 400);
          if (!method) return resJson({ success: false, key: 'withdraw_err_method', message: '请选择收款方式' }, 400);
          if (method !== 'wechat' && method !== 'alipay' && !method.startsWith('crypto_') && method !== 'okx_usdt' && method !== 'binance_usdt') return resJson({ success: false, key: 'withdraw_err_method', message: '请选择收款方式' }, 400);

          let finalQrCode = null;
          if (method.startsWith('crypto_')) {
            // 数字货币通过收款账号提现，无需二维码
            const acc = (account || '').trim();
            if (!acc) return resJson({ success: false, key: 'withdraw_err_qr', message: '请填写收款账号' }, 400);
            finalQrCode = acc;
          } else if (method === 'okx_usdt' || method === 'binance_usdt') {
            // OKX/Binance 通过邮箱提现，无需二维码
            const emailVal = (email || '').trim();
            if (!emailVal) return resJson({ success: false, key: 'withdraw_err_qr', message: '请填写收款邮箱' }, 400);
            finalQrCode = emailVal;
          } else {
            // 收款码若客户端未上传（复用已存），则从服务端取用，避免重复传输图片
            finalQrCode = qrCode;
            if (!finalQrCode) {
              const linkRow = await DB.prepare('SELECT value FROM link WHERE key = ?').bind(`withdraw_qr_${username}_${method}`).first();
              finalQrCode = linkRow?.value || null;
              if (!finalQrCode) {
                const histRow = await DB.prepare('SELECT qr_code FROM withdraw WHERE username = ? AND method = ? AND qr_code IS NOT NULL ORDER BY rowid DESC LIMIT 1').bind(username, method).first();
                finalQrCode = histRow?.qr_code || null;
              }
            }
            if (!finalQrCode) return resJson({ success: false, key: 'withdraw_err_qr', message: '请上传收款码' }, 400);
          }

          const user = await DB.prepare('SELECT balance, game_winnings FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ success: false, key: 'withdraw_err_user', message: '用户不存在' }, 404);

          const withdrawAmount = parseFloat(amount);
          const balance = parseFloat(user.balance || 0);
          const gameWinnings = parseFloat(user.game_winnings || 0);
          const maxWithdrawable = Math.min(balance, gameWinnings);

          if (withdrawAmount < 50) return resJson({ success: false, key: 'withdraw_err_min', message: '最低提现金额为50元' }, 400);
          if (withdrawAmount > maxWithdrawable) return resJson({ success: false, key: 'withdraw_err_balance', maxAmount: maxWithdrawable.toFixed(2), message: `可提现金额不足，最多可提现 ¥${maxWithdrawable.toFixed(2)}` }, 400);

          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const msgNow = new Date().toISOString().slice(0, 19).replace('T', ' ');

          await DB.prepare('UPDATE user SET game_winnings = game_winnings - ?, balance = balance - ? WHERE username = ?')
            .bind(withdrawAmount, withdrawAmount, username).run();

          await DB.prepare('INSERT INTO withdraw (username, amount, method, qr_code, status, created_at) VALUES (?, ?, ?, ?, ?, ?)')
            .bind(username, withdrawAmount, method, finalQrCode, 'pending', now).run();

          const cryptoLabelMap = { crypto_usdt_trc20: 'USDT(TRC20)', crypto_usdt_erc20: 'USDT(ERC20)', crypto_btc: 'BTC', crypto_eth: 'ETH', crypto_sol: 'SOL', crypto_usdc: 'USDC' };
          const methodLabel = method === 'wechat' ? '微信' : (method === 'alipay' ? '支付宝' : (cryptoLabelMap[method] || '数字货币'));
          await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
            .bind('immmor', `💰 新的提现申请！用户 ${username} 申请提现 ¥${withdrawAmount.toFixed(2)}（${methodLabel}）`, msgNow).run();
          await notifyAdmin('提现申请', `💰 新的提现申请！用户 ${username} 申请提现 ¥${withdrawAmount.toFixed(2)}（${methodLabel}）`);

          // 持久化收款码/账号，供下次提现自动填充（避免每次都要重新上传）
          try {
            if (method.startsWith('crypto_')) {
              await DB.prepare('INSERT OR REPLACE INTO link (key, value) VALUES (?, ?)')
                .bind(`withdraw_account_${username}_${method}`, finalQrCode).run();
            } else {
              await DB.prepare('INSERT OR REPLACE INTO link (key, value) VALUES (?, ?)')
                .bind(`withdraw_qr_${username}_${method}`, finalQrCode).run();
            }
          } catch {}

          return resJson({ success: true, key: 'withdraw_submitted', message: '提现申请已提交，我们会尽快处理' });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 提现：获取提现记录 ==========
      if (path === '/api/withdraw/history' && request.method === 'POST') {
        try {
          const { username } = await request.json();
          if (!username) return resJson({ success: false, message: '请先登录' }, 401);

          const result = await DB.prepare('SELECT * FROM withdraw WHERE username = ? ORDER BY id DESC LIMIT 50').bind(username).all();
          return resJson({ success: true, history: result.results || [] });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 实名认证：提交（姓名 + 身份证号 + 正反面图片）==========
      // 图片以 base64 存进 link 表（复用提现二维码的存储模式），user 表保持精简，避免拖慢登录/余额等高频查询。
      // 注意：D1 单行上限约 1MB，正反面图片需客户端压缩到单张 base64 < 1MB 再传。
      if (path === '/api/realname' && request.method === 'POST') {
        try {
          const { username, name, idNumber, idFront, idBack } = await request.json();
          if (!username) return resJson({ success: false, message: '请先登录' }, 401);
          if (!name || !String(name).trim()) return resJson({ success: false, message: '请输入真实姓名' }, 400);
          if (!/^\d{17}[\dXx]$/.test(idNumber || '')) return resJson({ success: false, message: '请输入有效的身份证号' }, 400);
          if (!idFront || !String(idFront).startsWith('data:image')) return resJson({ success: false, message: '请上传身份证正面' }, 400);
          if (!idBack || !String(idBack).startsWith('data:image')) return resJson({ success: false, message: '请上传身份证反面' }, 400);
          // D1 单行约 1MB 上限，base64 体积约为原图 1.37 倍，单张超过 ~730KB 直接拒绝
          if (idFront.length > 1000000 || idBack.length > 1000000) {
            return resJson({ success: false, message: '身份证图片过大，请压缩到 1MB 以内后重试' }, 400);
          }
          const user = await DB.prepare('SELECT 1 AS ok FROM user WHERE username = ?').bind(username).first();
          if (!user) return resJson({ success: false, message: '用户不存在' }, 404);

          const payload = JSON.stringify({
            name: String(name).trim(),
            idNumber: String(idNumber).trim(),
            idFront,
            idBack,
            status: 'pending',
            submittedAt: new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ')
          });
          await DB.prepare('INSERT OR REPLACE INTO link (key, value) VALUES (?, ?)').bind(`realname_${username}`, payload).run();
          return resJson({ success: true, message: '实名认证已提交，等待审核' });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 实名认证：查询本人状态 ==========
      if (path === '/api/realname' && request.method === 'GET') {
        try {
          const username = url.searchParams.get('username');
          if (!username) return resJson({ success: false, message: '请先登录' }, 401);
          const row = await DB.prepare('SELECT value FROM link WHERE key = ?').bind(`realname_${username}`).first();
          if (!row || !row.value) return resJson({ success: true, verified: false, status: 'none' });
          let data = {};
          try { data = JSON.parse(row.value || '{}'); } catch {}
          return resJson({ success: true, verified: data.status === 'approved', status: data.status || 'pending', name: data.name, idNumber: data.idNumber, idFront: data.idFront, idBack: data.idBack });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 实名认证：后台列表 ==========
      if (path === '/api/realname/list' && request.method === 'GET') {
        try {
          const status = url.searchParams.get('status') || '';
          const rows = await DB.prepare("SELECT key, value FROM link WHERE key LIKE 'realname_%' ORDER BY rowid DESC LIMIT 500").all();
          const list = [];
          for (const row of (rows.results || [])) {
            let data = {};
            try { data = JSON.parse(row.value || '{}'); } catch (e) {}
            if (status && (data.status || 'pending') !== status) continue;
            list.push({
              username: String(row.key).replace('realname_', ''),
              name: data.name || '',
              idNumber: data.idNumber || '',
              idFront: data.idFront || '',
              idBack: data.idBack || '',
              status: data.status || 'pending',
              submittedAt: data.submittedAt || ''
            });
          }
          return resJson({ success: true, data: list });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 实名认证：后台审核（通过/拒绝） ==========
      if (path === '/api/realname/review' && request.method === 'POST') {
        try {
          const { username, action, operator, reject_reason } = await request.json();
          if (!username || !['approve', 'reject'].includes(action)) return resJson({ success: false, message: '参数错误' }, 400);
          const key = `realname_${username}`;
          const row = await DB.prepare('SELECT value FROM link WHERE key = ?').bind(key).first();
          if (!row || !row.value) return resJson({ success: false, message: '无实名记录' }, 404);
          let data = {};
          try { data = JSON.parse(row.value || '{}'); } catch (e) {}
          if (data.status && data.status !== 'pending') return resJson({ success: false, message: '该申请已处理' }, 400);

          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const msgNow = new Date().toISOString().slice(0, 19).replace('T', ' ');
          data.status = action === 'approve' ? 'approved' : 'rejected';
          data.reviewed_at = now;
          data.reviewer = operator || 'admin';
          if (action === 'reject') data.reject_reason = (reject_reason || '').toString().trim();
          await DB.prepare('INSERT OR REPLACE INTO link (key, value) VALUES (?, ?)').bind(key, JSON.stringify(data)).run();

          if (action === 'approve') {
            await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
              .bind(username, '✅ 您的实名认证已通过审核', msgNow).run();
          } else {
            const reasonLine = data.reject_reason ? `（原因：${data.reject_reason}）` : '';
            await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
              .bind(username, `❌ 您的实名认证未通过${reasonLine}`, msgNow).run();
          }
          return resJson({ success: true, message: action === 'approve' ? '已通过' : '已拒绝' });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 提现：后台获取所有提现申请 ==========
      if (path === '/api/withdraw/list' && request.method === 'GET') {
        try {
          const status = url.searchParams.get('status') || '';
          let query = 'SELECT * FROM withdraw';
          let params = [];
          if (status && ['pending', 'approved', 'rejected'].includes(status)) {
            query += ' WHERE status = ?';
            params.push(status);
          }
          query += ' ORDER BY id DESC LIMIT 500';
          const result = params.length ? await DB.prepare(query).bind(...params).all() : await DB.prepare(query).all();
          return resJson({ success: true, data: result.results || [] });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 提现：后台审核（通过/拒绝） ==========
      if (path === '/api/withdraw/review' && request.method === 'POST') {
        try {
          const { id, action, operator, reject_reason } = await request.json();
          if (!id || !['approve', 'reject'].includes(action)) return resJson({ success: false, message: '参数错误' }, 400);

          const record = await DB.prepare('SELECT * FROM withdraw WHERE id = ?').bind(id).first();
          if (!record) return resJson({ success: false, message: '提现记录不存在' }, 404);
          if (record.status !== 'pending') return resJson({ success: false, message: '该申请已处理' }, 400);

          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const msgNow = new Date().toISOString().slice(0, 19).replace('T', ' ');

          if (action === 'approve') {
            await DB.prepare('UPDATE withdraw SET status = ?, reviewed_at = ?, reviewer = ? WHERE id = ?')
              .bind('approved', now, operator || 'admin', id).run();
            await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
              .bind(record.username, `✅ 您的提现申请 ¥${parseFloat(record.amount).toFixed(2)} 已通过审核，请注意查收`, msgNow).run();
          } else {
            const reason = (reject_reason || '').toString().trim();
            await DB.prepare('UPDATE withdraw SET status = ?, reviewed_at = ?, reviewer = ?, reject_reason = ? WHERE id = ?')
              .bind('rejected', now, operator || 'admin', reason, id).run();
            await DB.prepare('UPDATE user SET balance = balance + ?, game_winnings = game_winnings + ? WHERE username = ?')
              .bind(record.amount, record.amount, record.username).run();
            const reasonLine = reason ? `（原因：${reason}）` : '';
            await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
              .bind(record.username, `❌ 您的提现申请 ¥${parseFloat(record.amount).toFixed(2)} 已被拒绝，金额已退回${reasonLine}`, msgNow).run();
          }

          return resJson({ success: true, message: action === 'approve' ? '已通过' : '已拒绝' });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 邀请返现：GET 列表 / POST 审核（同一接口） ==========
      if (path === '/api/rebates') {
        if (request.method === 'GET') {
          try {
            const status = url.searchParams.get('status');
            const users = await DB.prepare('SELECT username, rebates FROM user WHERE rebates IS NOT NULL AND rebates != ""').all();
            const list = [];
            for (const u of (users.results || [])) {
              let rebates = [];
              try { rebates = JSON.parse(u.rebates || '[]'); } catch (e) {}
              for (const r of rebates) {
                if (status && r.status !== status) continue;
                list.push({ inviter: u.username, ...r });
              }
            }
            return resJson({ success: true, list });
          } catch (err) {
            return resJson({ success: false, message: err.message }, 500);
          }
        }
        if (request.method === 'POST') {
          try {
            const { inviter, invitee, action, operator } = await request.json();
            if (!inviter || !invitee || !['approve', 'reject'].includes(action)) {
              return resJson({ success: false, message: '参数错误' }, 400);
            }
            const inv = await DB.prepare('SELECT username, balance, rebates FROM user WHERE username = ?').bind(inviter).first();
            if (!inv) return resJson({ success: false, message: '邀请人不存在' }, 404);
            let rebates = [];
            try { rebates = JSON.parse(inv.rebates || '[]'); } catch (e) {}
            const rec = rebates.find(r => r.invitee === invitee && r.status === 'pending');
            if (!rec) return resJson({ success: false, message: '无待审核记录' }, 404);

            const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
            const msgNow = new Date().toISOString().slice(0, 19).replace('T', ' ');
            rec.status = action === 'approve' ? 'approved' : 'rejected';
            rec.reviewed_at = now;
            rec.reviewer = operator || 'admin';
            await DB.prepare('UPDATE user SET balance = balance + ?, game_winnings = COALESCE(game_winnings, 0) + ?, rebates = ? WHERE username = ?')
              .bind(action === 'approve' ? rec.rebate : 0, action === 'approve' ? rec.rebate : 0, JSON.stringify(rebates), inviter).run();
            if (action === 'approve') {
              await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
                .bind(inviter, `✅ 邀请返现 ¥${parseFloat(rec.rebate).toFixed(2)}（来自 ${invitee} 的 VIP 订单）已审核通过，已发放到余额`, msgNow).run();
            } else {
              await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
                .bind(inviter, `❌ 邀请返现 ¥${parseFloat(rec.rebate).toFixed(2)}（来自 ${invitee} 的 VIP 订单）未通过审核`, msgNow).run();
            }
            return resJson({ success: true, message: action === 'approve' ? '已通过并发放' : '已拒绝' });
          } catch (err) {
            return resJson({ success: false, message: err.message }, 500);
          }
        }
      }

      // ========== 提现：用户主动取消 ==========
      if (path === '/api/withdraw/cancel' && request.method === 'POST') {
        try {
          const { id, username } = await request.json();
          if (!id || !username) return resJson({ success: false, message: '参数错误' }, 400);

          const record = await DB.prepare('SELECT * FROM withdraw WHERE id = ?').bind(id).first();
          if (!record) return resJson({ success: false, message: '提现记录不存在' }, 404);
          if (record.username !== username) return resJson({ success: false, message: '无权操作此申请' }, 403);
          if (record.status !== 'pending') return resJson({ success: false, message: '仅待处理申请可取消' }, 400);

          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const msgNow = new Date().toISOString().slice(0, 19).replace('T', ' ');

          await DB.prepare('UPDATE withdraw SET status = ?, reviewed_at = ?, reviewer = ?, reject_reason = ? WHERE id = ?')
            .bind('cancelled', now, username, '用户主动取消', id).run();
          await DB.prepare('UPDATE user SET balance = balance + ?, game_winnings = game_winnings + ? WHERE username = ?')
            .bind(record.amount, record.amount, record.username).run();
          await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
            .bind(record.username, `↩️ 您已取消提现申请 ¥${parseFloat(record.amount).toFixed(2)}，金额已退回账户`, msgNow).run();

          return resJson({ success: true, message: '已取消' });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 赠送抽奖（管理员指定结果，支持批量/分类） ==========
      if (path === '/api/admin/gift-bet' && request.method === 'POST') {
        try {
          const { username, usernames, target, game_type, prize, operator } = await request.json();
          if (!['wheel', 'slot', 'scratch'].includes(game_type) || prize == null) {
            return resJson({ success: false, message: '参数错误' }, 400);
          }
          const prizeVal = parseFloat(prize);
          if (isNaN(prizeVal) || prizeVal < 0) return resJson({ success: false, message: '金额无效' }, 400);

          // 解析接收用户：分类(target) 或 显式名单(usernames)
          const targetSql = {
            all: 'SELECT username FROM user',
            vip: "SELECT username FROM user WHERE v_expire_date IS NOT NULL AND v_expire_date > ?",
            nonvip: "SELECT username FROM user WHERE v_expire_date IS NULL OR v_expire_date <= ?",
            trusted: "SELECT username FROM user WHERE trusted = 'yes'",
            untrusted: "SELECT username FROM user WHERE trusted = 'try'"
          };

          let resolved = [];
          if (target && target !== 'single') {
            const q = targetSql[target];
            if (!q) return resJson({ success: false, message: '无效的分类目标' }, 400);
            const now = new Date().toISOString().slice(0, 19).replace('T', ' ');
            const stmt = q.includes('?') ? DB.prepare(q).bind(now) : DB.prepare(q);
            const rows = await stmt.all();
            resolved = (rows.results || []).map(r => r.username);
          } else {
            // single / 显式名单：支持字符串(逗号/空格/换行分隔)或数组
            let list = [];
            if (Array.isArray(usernames)) list = usernames;
            else if (typeof usernames === 'string') list = usernames.split(/[\s,，、]+/).filter(Boolean);
            else if (username) list = [username];
            resolved = [...new Set(list.map(s => s.trim()).filter(Boolean))];
          }

          if (resolved.length === 0) return resJson({ success: false, message: '未指定任何接收用户' }, 400);

          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          const msgNow = new Date().toISOString().slice(0, 19).replace('T', ' ');
          const gameNames = { wheel: '幸运转盘', slot: '摇摇机', scratch: '刮刮乐' };

          let successCount = 0;
          let failedNames = [];
          for (const u of resolved) {
            try {
              const user = await DB.prepare('SELECT username FROM user WHERE username = ?').bind(u).first();
              if (!user) { failedNames.push(u); continue; }
              await DB.prepare('INSERT INTO gift_bet (username, game_type, prize, status, created_at) VALUES (?, ?, ?, "pending", ?)')
                .bind(u, game_type, prizeVal, now).run();
              await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)')
                .bind(u, `🎁 Phantom赠送您一次${gameNames[game_type]}，请进入游戏领取|${game_type}`, msgNow).run();
              successCount++;
            } catch (e) { failedNames.push(u); }
          }

          if (successCount === 0) return resJson({ success: false, message: `赠送失败，用户均不存在：${failedNames.join(', ')}` }, 404);
          const msg = `已成功赠送 ${successCount} 人 ${gameNames[game_type]} ¥${prizeVal.toFixed(2)}` + (failedNames.length ? `；跳过不存在用户：${failedNames.join(', ')}` : '');
          return resJson({ success: true, message: msg, data: { total: successCount, failed: failedNames } });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 领取赠送抽奖 ==========
      if (path === '/api/game/claim-gift' && request.method === 'POST') {
        try {
          const { username, game_type } = await request.json();
          if (!username || !['wheel', 'slot', 'scratch'].includes(game_type)) {
            return resJson({ success: false, message: '参数错误' }, 400);
          }
          const gift = await DB.prepare('SELECT * FROM gift_bet WHERE username = ? AND game_type = ? AND status = "pending" ORDER BY id ASC LIMIT 1').bind(username, game_type).first();
          if (!gift) return resJson({ success: false, gift: false });

          await DB.prepare('UPDATE gift_bet SET status = "claimed" WHERE id = ?').bind(gift.id).run();

          const now = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 19).replace('T', ' ');
          await DB.prepare('INSERT INTO game_bet (username, game_type, cost, prize, result, created_at) VALUES (?, ?, 0, ?, ?, ?)')
            .bind(username, game_type, gift.prize, '🎁 赠送', now).run();
          if (gift.prize > 0) {
            await DB.prepare('UPDATE user SET balance = balance + ? WHERE username = ?')
              .bind(gift.prize, username).run();
          }
          const user = await DB.prepare('SELECT balance FROM user WHERE username = ?').bind(username).first();
          const resp = { success: true, gift: true, prize: gift.prize, balance: user.balance };
          if (game_type === 'slot') {
            const symMap = { 200: '7️⃣', 100: '💎', 50: '⭐', 30: '🍒', 25: '⭐', 15: '🍒' };
            const s = symMap[gift.prize] || '🍒';
            resp.symbols = (gift.prize >= 30 && [200,100,50,30].includes(gift.prize)) ? [s, s, s] : [s, s, '🍋'];
            await DB.prepare('UPDATE game_bet SET result = ? WHERE id = last_insert_rowid()').bind(resp.symbols.join(' ')).run();
          }
          return resJson(resp);
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 优惠券管理（管理员） ==========
      // 单一接口：POST /api/admin/coupons，按 action 区分 list / save(upsert) / delete
      if (path === '/api/admin/coupons' && request.method === 'POST') {
        try {
          const { action, code, discount_amount, type, expires_at, max_uses, active } = await request.json();
          if (action === 'list') {
            const rows = await DB.prepare('SELECT * FROM coupons ORDER BY code').all();
            return resJson({ success: true, data: (rows.results || []) });
          }
          if (action === 'delete') {
            if (!code) return resJson({ success: false, message: '缺少优惠码' }, 400);
            await DB.prepare('DELETE FROM coupons WHERE code = ?').bind(String(code).trim()).run();
            return resJson({ success: true, message: '优惠券已删除' });
          }
          // 默认 save：新增或更新（upsert，保留 used_count）
          if (!code || !String(code).trim()) return resJson({ success: false, message: '优惠码不能为空' }, 400);
          const c = String(code).trim();
          const amt = parseFloat(discount_amount);
          if (isNaN(amt) || amt < 0) return resJson({ success: false, message: '优惠值无效' }, 400);
          const t = (type === 'percent') ? 'percent' : 'fixed';
          const mu = Math.max(0, parseInt(max_uses) || 0);
          const act = (active === 0 || active === false) ? 0 : 1;
          await DB.prepare(`INSERT INTO coupons (code, discount_amount, type, active, expires_at, max_uses) VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(code) DO UPDATE SET discount_amount = excluded.discount_amount, type = excluded.type, active = excluded.active, expires_at = excluded.expires_at, max_uses = excluded.max_uses`)
            .bind(c, amt, t, act, expires_at || null, mu).run();
          return resJson({ success: true, message: '优惠券已保存' });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 广告点击统计接口（数据存于 user 表） ==========
      if (path === '/api/ad-click') {
        // 记录点击：POST /api/ad-click  body { ad_id, username, content? }
        if (request.method === 'POST') {
          try {
            const { ad_id, username, content } = await request.json();
            if (!ad_id) return resJson({ code: 400, msg: '缺少 ad_id' }, 400);
            if (!username) return resJson({ code: 200, msg: '匿名点击不记录' });
            const user = await DB.prepare('SELECT ad_clicks FROM user WHERE username = ?').bind(username).first();
            if (!user) return resJson({ code: 404, msg: '用户不存在' }, 404);
            const clicks = user.ad_clicks ? JSON.parse(user.ad_clicks) : {};
            const cur = clicks[ad_id] || { count: 0, times: [] };
            cur.count++;
            cur.times.push(new Date().toISOString());
            if (content && !cur.content) cur.content = content;
            clicks[ad_id] = cur;
            await DB.prepare('UPDATE user SET ad_clicks = ? WHERE username = ?').bind(JSON.stringify(clicks), username).run();
            return resJson({ code: 200, msg: '记录成功', count: cur.count });
          } catch (err) {
            return resJson({ code: 500, msg: '记录失败', error: err.message }, 500);
          }
        }
        // 查询统计：汇总所有用户的广告点击
        const rows = await DB.prepare('SELECT ad_clicks FROM user WHERE ad_clicks IS NOT NULL AND ad_clicks != "{}"').all();
        const summary = {}, info = {};
        rows.results.forEach(r => {
          const c = JSON.parse(r.ad_clicks || '{}');
          for (const [k, v] of Object.entries(c)) {
            summary[k] = (summary[k] || 0) + (v.count || 0);
            if (v.content) info[k] = v.content;
          }
        });
        const total = Object.values(summary).reduce((a, b) => a + b, 0);
        return resJson({ code: 200, data: summary, info, total });
      }

      // ========== 仪表盘聚合统计接口（首页图表调用，部署于 NEW_API_BASE）==========
      if (path === '/api/stats/dashboard' && request.method === 'GET') {
        try {
          if (!DB) return resJson({ code: 500, msg: '数据库未绑定' }, 500);

          // 每个数据源独立容错：某张表/列不存在只影响对应图表，不会整体 500
          const safeQuery = async (sql) => {
            try { return (await DB.prepare(sql).all()).results || []; }
            catch (e) { console.error('[dashboard] 查询失败:', sql, e.message); return []; }
          };
          const dayLabels = () => {
            const arr = [];
            for (let i = 6; i >= 0; i--) {
              const d = new Date(); d.setDate(d.getDate() - i);
              arr.push({ ds: d.toISOString().slice(0, 10), label: `${d.getMonth() + 1}/${d.getDate()}` });
            }
            return arr;
          };
          const days = dayLabels();

          // ---- 用户余额 & 价格套餐分布 & 代理 ----
          const users = await safeQuery('SELECT balance, price_plan, v_expire_date, invite_code, last_checkin FROM user');
          const totalUsers = users.length;
          const totalBalance = users.reduce((s, u) => s + (parseFloat(u.balance) || 0), 0);
          const nowISO = new Date().toISOString();
          const vipUsers = users.filter(u => u.v_expire_date && u.v_expire_date > nowISO).length;
          const agentUsers = users.filter(u => u.invite_code).length;
          const planMap = {};
          users.forEach(u => { const k = u.price_plan || '免费'; planMap[k] = (planMap[k] || 0) + 1; });
          const planLabels = Object.keys(planMap);
          const planData = Object.values(planMap);

          // ---- 游戏下注 & 派奖（全量，按用户聚合用于智能运营）----
          const gameRows = await safeQuery('SELECT username, game_type, cost, prize, created_at FROM game_bet');
          const gameLabels = days.map(d => d.label);
          const gameRecent = gameRows.filter(r => (r.created_at || '').slice(0, 10) >= days[0].ds);
          const gameBetData = days.map(d => gameRecent.filter(r => (r.created_at || '').slice(0, 10) === d.ds).reduce((s, r) => s + (parseFloat(r.cost) || 0), 0));
          const gameWinData = days.map(d => gameRecent.filter(r => (r.created_at || '').slice(0, 10) === d.ds).reduce((s, r) => s + (parseFloat(r.prize) || 0), 0));
          const gameTotalBet = gameRecent.reduce((s, r) => s + (parseFloat(r.cost) || 0), 0);
          const gameTotalWin = gameRecent.reduce((s, r) => s + (parseFloat(r.prize) || 0), 0);

          // 按用户聚合游戏行为（供智能运营模块复用，无需独立接口）
          const gameByUser = {};
          const gameTypeMap = {};
          gameRows.forEach(r => {
            const u = r.username;
            if (!gameByUser[u]) gameByUser[u] = { username: u, bet: 0, win: 0, plays: 0, lastPlay: null, types: {} };
            const o = gameByUser[u];
            o.bet += parseFloat(r.cost) || 0;
            o.win += parseFloat(r.prize) || 0;
            o.plays += 1;
            const t = r.created_at ? new Date(r.created_at).getTime() : null;
            if (t && (o.lastPlay === null || t > o.lastPlay)) o.lastPlay = t;
            if (r.game_type) { o.types[r.game_type] = (o.types[r.game_type] || 0) + 1; gameTypeMap[r.game_type] = (gameTypeMap[r.game_type] || 0) + 1; }
          });
          const gameUserList = Object.values(gameByUser).map(o => ({
            username: o.username,
            bet: parseFloat(o.bet.toFixed(2)),
            win: parseFloat(o.win.toFixed(2)),
            net: parseFloat((o.win - o.bet).toFixed(2)),
            plays: o.plays,
            lastPlay: o.lastPlay ? new Date(o.lastPlay).toISOString() : null,
            favType: Object.keys(o.types).sort((a, b) => o.types[b] - o.types[a])[0] || '-'
          }));
          const gameAllBet = gameUserList.reduce((s, u) => s + u.bet, 0);
          const gameAllWin = gameUserList.reduce((s, u) => s + u.win, 0);
          const gameOverview = {
            players: gameUserList.length,
            totalBet: parseFloat(gameAllBet.toFixed(2)),
            totalWin: parseFloat(gameAllWin.toFixed(2)),
            totalPlays: gameRows.length,
            houseEdge: parseFloat((gameAllBet - gameAllWin).toFixed(2)),
            typeLabels: Object.keys(gameTypeMap),
            typeData: Object.values(gameTypeMap)
          };

          // ---- 提现统计 & 审核漏斗 ----
          const wRows = await safeQuery('SELECT amount, status FROM withdraw');
          const withdrawPending = wRows.filter(r => r.status === 'pending').length;
          const withdrawApproved = wRows.filter(r => r.status === 'approved').length;
          const withdrawRejected = wRows.filter(r => r.status === 'rejected').length;
          const withdrawTotal = wRows.reduce((s, r) => s + (parseFloat(r.amount) || 0), 0);

          // ---- 竞猜下注分布（按状态）----
          const fRows = await safeQuery('SELECT status FROM football_bet');
          const fbStatusMap = {};
          fRows.forEach(r => { const k = r.status || 'unknown'; fbStatusMap[k] = (fbStatusMap[k] || 0) + 1; });
          const fbLabels = Object.keys(fbStatusMap);
          const fbData = Object.values(fbStatusMap);

          // ---- 签到活跃（最近7天，last_checkin 存于 user 表，格式 YYYY-MM-DD）----
          const checkinLabels = days.map(d => d.label);
          const checkinData = days.map(d => users.filter(u => (u.last_checkin || '').slice(0, 10) === d.ds).length);

          return resJson({
            code: 200,
            msg: '查询成功',
            data: {
              totalUsers,
              totalBalance: parseFloat(totalBalance.toFixed(2)),
              vipUsers,
              agentUsers,
              planLabels,
              planData,
              gameLabels,
              gameBetData,
              gameWinData,
              gameTotalBet: parseFloat(gameTotalBet.toFixed(2)),
              gameTotalWin: parseFloat(gameTotalWin.toFixed(2)),
              gameByUser,
              gameOverview,
              withdrawPending,
              withdrawApproved,
              withdrawRejected,
              withdrawTotal: parseFloat(withdrawTotal.toFixed(2)),
              fbLabels,
              fbData,
              checkinLabels,
              checkinData
            }
          });
        } catch (err) {
          return resJson({ code: 500, msg: '查询失败', error: String(err) }, 500);
        }
      }

      // ========== AI 对话接口（非流式，默认 Agnes AI；可插拔其它模型） ==========
      if (path === '/api/ai-chat' && request.method === 'POST') {
        try {
          const params = await request.json();
          const { messages, provider, model, temperature, maxTokens } = params;
          if (!Array.isArray(messages) || messages.length === 0) {
            return resJson({ code: 400, msg: 'messages 不能为空，且需为数组' }, 400);
          }
          // 简单校验每条消息结构
          for (const m of messages) {
            if (!m || !['system', 'user', 'assistant'].includes(m.role) || typeof m.content !== 'string') {
              return resJson({ code: 400, msg: 'messages 中存在非法消息（需含 role(user/system/assistant) 与 content 字符串）' }, 400);
            }
          }
          const result = await callAI(env, { provider, model, messages, temperature, maxTokens });
          return resJson({
            code: 200,
            msg: 'ok',
            data: {
              reply: result.reply,
              model: result.model,
              provider: provider || 'agnes',
            },
          });
        } catch (err) {
          console.error('AI 对话错误:', err);
          return resJson({ code: 500, msg: 'AI 调用失败：' + err.message }, 500);
        }
      }

      // ========== 接码记录（真实持久化到 D1 sms_history 表，单一接口按 action 区分） ==========
      // POST /api/sms/history
      //   action: 'list' -> 读取该用户全部记录（不懒加载，一次性返回，最多 500 条）
      //   action: 'add'  -> 收到验证码时插入一条记录（service/country/number/code/cost）
      if (path === '/api/sms/history' && request.method === 'POST') {
        try {
          const body = await request.json();
          if (!body.username) return resJson({ success: false, message: '请先登录' }, 401);

          // 租号成功：插入一条待接收的空记录（code 暂空，status=pending）
          if (body.action === 'rent') {
            const info = await DB.prepare(
              "INSERT INTO sms_history (username, service, country, number, code, cost, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, datetime('now','localtime'))"
            ).bind(
              body.username,
              body.service || '',
              body.country || '',
              body.number || '',
              '',
              Number(body.cost || 0),
              'pending'
            ).run();
            return resJson({ success: true, id: info.meta ? info.meta.last_row_id : null });
          }

          // 收到验证码：回填 code 并把状态置为 received
          if (body.action === 'updateCode') {
            await DB.prepare(
              "UPDATE sms_history SET code = ?, status = ? WHERE id = ? AND username = ?"
            ).bind(body.code || '', 'received', body.id, body.username).run();
            return resJson({ success: true });
          }

          // 默认：list
          const result = await DB.prepare('SELECT * FROM sms_history WHERE username = ? ORDER BY id DESC LIMIT 500').bind(body.username).all();
          return resJson({ success: true, history: result.results || [] });
        } catch (err) {
          return resJson({ success: false, message: err.message }, 500);
        }
      }

      // ========== 默认接口提示 ==========
      return resJson({
        code: 200,
        msg: 'Worker+D1 服务正常 ✅'
      });

    } catch (err) {
      return resJson({
        code: 500,
        msg: '服务器错误',
        error: err.message,
        tip: '优先检查D1绑定的Variable name是否为 DB'
      }, 500);
    }
  },

  // ========== Cloudflare Worker 定时任务 ==========
  async scheduled(event, env, ctx) {
    console.log('定时任务开始执行:', new Date().toISOString());
    
    try {
      const DB = env.DB;
      if (!DB) {
        console.error('数据库绑定失败！');
        return;
      }

      // 清理：删除 2 个月前且已读的消息
      // created_at 为 UTC 文本 'YYYY-MM-DD HH:MM:SS'，与 datetime('now','-2 months') 可直接按字典序比较
      try {
        const delRes = await DB
          .prepare(`DELETE FROM messages WHERE is_read = 1 AND created_at < datetime('now', '-2 months')`)
          .run();
        const deleted = delRes?.meta?.changes ?? 0;
        if (deleted > 0) console.log(`已清理 ${deleted} 条 2 个月前已读消息`);
      } catch (e) {
        console.error('清理过期消息失败:', e);
      }

      // 计算过期前1天和当前时间
      const now = new Date();
      const oneDayLater = new Date(now.getTime() + 24 * 60 * 60 * 1000);
      const nowStr = now.toISOString().slice(0, 19).replace('T', ' ');
      const oneDayLaterStr = oneDayLater.toISOString().slice(0, 19).replace('T', ' ');
      
      // 优化：直接在数据库层面过滤，只查询需要续费的用户
      // 条件：开启自动续费 且 (已过期 或 1天内过期)
      const usersResult = await DB
        .prepare(`
          SELECT username, v_expire_date, v_token, v_link_clash, v_link_v2ray, auto_rewn, balance, price_plan 
          FROM user 
          WHERE auto_rewn = 1 
          AND (v_expire_date IS NULL OR v_expire_date <= ?)
        `)
        .bind(oneDayLaterStr)
        .all();
      
      if (!usersResult.results || usersResult.results.length === 0) {
        console.log('没有需要自动续费的用户');
        return;
      }
      
      const users = usersResult.results;
      const results = [];
      
      console.log(`找到 ${users.length} 个可能需要续费的用户`);
      
      // 处理每个用户的自动续费
      for (const user of users) {
        try {
          const result = await autoRenewUser(DB, user);
          if (result) {
            results.push(result);
            console.log(`用户 ${user.username} 自动续费成功: ¥${result.amount}, ${result.days}天`);
          }
        } catch (err) {
          console.error(`处理用户 ${user.username} 时出错:`, err);
        }
      }
      
      console.log(`定时任务执行完成，共检查 ${users.length} 个用户，成功续费 ${results.length} 个用户`);
      
      // 如果有续费成功的用户，给管理员发送汇总通知（仅中文）
      if (results.length > 0) {
        const now = new Date().toISOString().slice(0,19).replace('T',' ');
        const totalAmount = results.reduce((sum, r) => sum + r.amount, 0);
        await DB.prepare('INSERT INTO messages (username, content, created_at, is_read) VALUES (?, ?, ?, 0)').bind('immmor', `定时任务执行完成！共续费 ${results.length} 个用户，总金额 ¥${totalAmount}`, now).run();
        await notifyAdmin('自动续费汇总', `定时任务执行完成！共续费 ${results.length} 个用户，总金额 ¥${totalAmount}`);
      }

      // 定时任务顺带请求一次外部订单接口（与现有定时任务同频）
      try {
        const ts = new Date().toISOString().slice(0, 19).replace('T', ' ');
        const ordersRes = await fetch('https://funbua.uk/api/orders?page=1&limit=3');
        const ordersData = await ordersRes.json().catch(() => null);
        const orderCount = ordersData?.data?.pagination?.total
          ?? (Array.isArray(ordersData?.data?.orders) ? ordersData.data.orders.length : 0);
      } catch (e) {
        console.error('请求订单接口失败:', e);
      }
      
    } catch (err) {
      console.error('定时任务执行出错:', err);
    }
  },
};