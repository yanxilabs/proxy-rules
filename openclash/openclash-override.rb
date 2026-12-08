#!/usr/bin/env ruby
# encoding: utf-8
# OpenClash 覆写脚本（配合 yanxilabs/proxy-rules 实现多端规则同步）
# 用法：ruby -E UTF-8 openclash-override.rb <config.yaml>

require 'yaml'

config_path = ARGV[1] || ARGV[0]
abort 'Usage: ruby openclash-override.rb <config.yaml>' unless config_path && File.file?(config_path)

raw = File.read(config_path)
begin
  data = YAML.safe_load(raw, aliases: true)
rescue Psych::SyntaxError, ArgumentError
  fixed = raw.gsub(/(?<=[\[,])\s*((?:https?|tls|quic|dhcp):\/\/[^,\]]+)/) { " \"#{$1.strip}\"" }
  data = YAML.load(fixed)
end
abort "Invalid Clash config: #{config_path}" unless data.is_a?(Hash)

RAW_BASE = 'https://raw.githubusercontent.com/yanxilabs/proxy-rules/main/clash/'
TEST_URL = 'http://www.gstatic.com/generate_204'
INFO_RE = /套餐|到期|重置|订阅|剩余|流量|官网|过期|距离|流量重置/

REGIONS = [
  ['香港 · 自动', '香港|HK|Hong\\s*Kong'],
  ['新加坡 · 自动', '新加坡|狮城|SG|Singapore'],
  ['日本 · 自动', '日本|JP|Japan'],
  ['美国 · 自动', '美国|US|United\\s*States|America'],
  ['台湾 · 自动', '台湾|TW|Taiwan'],
  ['韩国 · 自动', '韩国|KR|Korea']
].freeze

REMAP = {
  '全球直连' => '国内直连', 'DIRECT' => 'DIRECT', 'REJECT' => 'REJECT',
  '节点选择' => '默认代理', 'PROXY' => '默认代理', 'Proxy' => '默认代理', '默认' => '默认代理',
  '漏网之鱼' => '兜底分流', 'Final' => '兜底分流',
  '广告拦截' => '隐私拦截', '应用净化' => '隐私拦截', '全球拦截' => '隐私拦截',
  'ChatGPT' => 'OpenAI', 'OpenAI' => 'OpenAI', 'GPT' => 'OpenAI',
  'Claude' => 'Claude', 'Gemini' => 'Gemini', 'Google' => '默认代理',
  'YouTube' => 'YouTube', 'TikTok' => 'TikTok', 'Telegram' => 'Telegram',
  'Netflix' => '流媒体', 'NETFLIX' => '流媒体', 'Disney' => '流媒体', 'Disney+' => '流媒体',
  '国外媒体' => '流媒体', '国际媒体' => '流媒体', '流媒体' => '流媒体', 'Spotify' => 'Spotify',
  '游戏平台' => '游戏网络', 'Steam' => '游戏网络',
  '苹果服务' => '国内直连', '微软服务' => '国内直连',
  '台湾节点' => '台湾服务', '台湾' => '台湾服务', 'TW' => '台湾服务'
}.freeze

proxies = Array(data['proxies']).select do |p|
  p.is_a?(Hash) && p['name'] && !p['name'].to_s.match?(INFO_RE)
end
abort 'No valid proxies found after filtering' if proxies.empty?

names = proxies.map { |p| p['name'].to_s }
region_lists = {}
REGIONS.each do |gname, pat|
  re = Regexp.new(pat, Regexp::IGNORECASE)
  matched = names.select { |n| n.match?(re) }
  region_lists[gname] = matched unless matched.empty?
end

ai_re = /新加坡|狮城|SG|Singapore|日本|JP|Japan|美国|US|United\s*States|America/i
ai_nodes = names.select { |n| n.match?(ai_re) }
if ai_nodes.empty?
  non_hk = names.reject { |n| n.match?(/香港|HK|Hong\s*Kong|俄罗斯|RU|Russia|中国|国内|回国/i) }
  ai_nodes = non_hk.empty? ? names : non_hk
end

auto_groups = ['AI · 自动'] + region_lists.keys + ['智能最优']

make_service_group = lambda do |gname, default_target|
  members = ([default_target] + auto_groups + names + ['DIRECT']).uniq
  { 'name' => gname, 'type' => 'select', 'proxies' => members }
end

groups = []
default_members = []
default_members << '香港 · 自动' if region_lists.key?('香港 · 自动')
if region_lists.key?('新加坡 · 自动')
  default_members << '新加坡 · 自动'
  default_members << '新加坡 · 容灾'
end
['日本 · 自动', '美国 · 自动', '台湾 · 自动', '韩国 · 自动'].each do |g|
  default_members << g if region_lists.key?(g)
end
default_members << 'AI · 自动'
default_members << '智能最优'
default_members.concat(names)
default_members << 'DIRECT'
groups << { 'name' => '默认代理', 'type' => 'select', 'proxies' => default_members.uniq }

groups << {
  'name' => 'AI · 自动', 'type' => 'url-test',
  'url' => TEST_URL, 'interval' => 300, 'tolerance' => 50, 'lazy' => true,
  'proxies' => ai_nodes
}

if region_lists.key?('新加坡 · 自动')
  sg_nodes = region_lists['新加坡 · 自动']
  groups << {
    'name' => '新加坡 · 自动', 'type' => 'url-test',
    'url' => TEST_URL, 'interval' => 300, 'tolerance' => 50,
    'proxies' => sg_nodes
  }
  groups << {
    'name' => '新加坡 · 容灾', 'type' => 'fallback',
    'url' => TEST_URL, 'interval' => 180,
    'proxies' => sg_nodes
  }
end

region_lists.each do |gname, list|
  next if gname == '新加坡 · 自动'
  groups << {
    'name' => gname, 'type' => 'url-test',
    'url' => TEST_URL, 'interval' => 300, 'tolerance' => 50,
    'proxies' => list
  }
end

groups << {
  'name' => '智能最优', 'type' => 'url-test',
  'url' => TEST_URL, 'interval' => 300, 'tolerance' => 50,
  'proxies' => names
}

%w[Gemini OpenAI Claude TikTok 流媒体].each { |g| groups << make_service_group.call(g, 'AI · 自动') }
%w[YouTube Telegram Spotify 游戏网络].each { |g| groups << make_service_group.call(g, '默认代理') }

my_nodes = names.select { |n| n.match?(/马来西亚|MY/i) }
ph_nodes = names.select { |n| n.match?(/菲律宾|PH/i) }
th_nodes = names.select { |n| n.match?(/泰国|TH/i) }
dcard_extra = (my_nodes + ph_nodes + th_nodes).uniq
dcard_def = dcard_extra.first || (region_lists.key?('台湾 · 自动') ? '台湾 · 自动' : '默认代理')
dcard_members = ([dcard_def] + dcard_extra + auto_groups + names + ['DIRECT']).uniq
groups << { 'name' => 'Dcard', 'type' => 'select', 'proxies' => dcard_members }

tw_def = region_lists.key?('台湾 · 自动') ? '台湾 · 自动' : '默认代理'
groups << make_service_group.call('台湾服务', tw_def)

groups << { 'name' => '国内直连', 'type' => 'select', 'proxies' => ['DIRECT', '默认代理'] }
groups << { 'name' => '隐私拦截', 'type' => 'select', 'proxies' => ['REJECT', 'DIRECT'] }
groups << { 'name' => '兜底分流', 'type' => 'select', 'proxies' => ['默认代理', '国内直连', 'DIRECT'] }

valid_targets = groups.map { |g| g['name'] }.each_with_object({}) { |n, h| h[n] = true }
valid_targets['DIRECT'] = true
valid_targets['REJECT'] = true
valid_targets['PASS'] = true

rule_providers = {}
{
  'custom-direct' => 'direct.yaml',
  'custom-reject' => 'reject.yaml',
  'custom-ai-gemini' => 'ai-gemini.yaml',
  'dcard' => 'dcard.yaml',
  'taiwan' => 'taiwan.yaml',
  'custom-proxy' => 'proxy.yaml'
}.each do |pname, fname|
  rule_providers[pname] = {
    'type' => 'http',
    'behavior' => 'classical',
    'format' => 'yaml',
    'url' => "#{RAW_BASE}#{fname}",
    'path' => "./rule_provider/#{fname}",
    'proxy' => '默认代理',
    'interval' => 3600
  }
end

prepend_rules = [
  'IP-CIDR,127.0.0.0/8,DIRECT,no-resolve',
  'IP-CIDR,10.0.0.0/8,DIRECT,no-resolve',
  'IP-CIDR,172.16.0.0/12,DIRECT,no-resolve',
  'IP-CIDR,192.168.0.0/16,DIRECT,no-resolve',
  'IP-CIDR,169.254.0.0/16,DIRECT,no-resolve',
  'IP-CIDR,100.64.0.0/10,DIRECT,no-resolve',
  'IP-CIDR6,::1/128,DIRECT,no-resolve',
  'IP-CIDR6,fc00::/7,DIRECT,no-resolve',
  'IP-CIDR6,fe80::/10,DIRECT,no-resolve',
  'RULE-SET,custom-direct,国内直连',
  'RULE-SET,custom-reject,隐私拦截',
  'GEOSITE,category-ads-all,隐私拦截',
  'GEOSITE,category-ads-ir,隐私拦截'
]

service_rules = [
  'RULE-SET,custom-ai-gemini,Gemini',
  'GEOSITE,openai,OpenAI',
  'DOMAIN-SUFFIX,openai.com,OpenAI',
  'DOMAIN-SUFFIX,chatgpt.com,OpenAI',
  'DOMAIN-SUFFIX,oaistatic.com,OpenAI',
  'DOMAIN-SUFFIX,oaiusercontent.com,OpenAI',
  'DOMAIN-SUFFIX,sora.com,OpenAI',
  'DOMAIN-SUFFIX,ai.com,OpenAI',
  'GEOSITE,anthropic,Claude',
  'DOMAIN-SUFFIX,anthropic.com,Claude',
  'DOMAIN-SUFFIX,claude.ai,Claude',
  'DOMAIN-SUFFIX,claude.com,Claude',
  'DOMAIN-SUFFIX,clau.de,Claude',
  'DOMAIN-SUFFIX,claudeusercontent.com,Claude',
  'GEOSITE,youtube,YouTube',
  'GEOSITE,tiktok,TikTok',
  'GEOSITE,telegram,Telegram',
  'GEOSITE,netflix,流媒体',
  'GEOSITE,disney,流媒体',
  'GEOSITE,spotify,Spotify',
  'GEOSITE,steam,游戏网络',
  'GEOSITE,epicgames,游戏网络',
  'GEOSITE,playstation,游戏网络',
  'GEOSITE,nintendo,游戏网络',
  'GEOSITE,xbox,游戏网络',
  'RULE-SET,dcard,Dcard',
  'GEOSITE,dcard,Dcard',
  'RULE-SET,taiwan,台湾服务',
  'GEOSITE,bahamut,台湾服务',
  'GEOSITE,kktv,台湾服务',
  'GEOSITE,mobile01,台湾服务',
  'GEOSITE,momo,台湾服务',
  'GEOSITE,pchome,台湾服务',
  'RULE-SET,custom-proxy,默认代理',
  'GEOSITE,github,默认代理',
  'GEOSITE,google,默认代理',
  'GEOSITE,apple-cn,国内直连',
  'GEOSITE,apple,默认代理',
  'GEOSITE,microsoft@cn,国内直连',
  'GEOSITE,onedrive,国内直连'
]

upstream_rules = []
Array(data['rules']).each do |raw|
  r = raw.to_s.strip
  next if r.empty? || r.start_with?('PROCESS-NAME,', 'MATCH,')
  parts = r.split(',')
  next if parts.length < 2
  parts = [parts[0]] + parts[1..].map(&:strip)
  ti = %w[no-resolve src].include?(parts[-1]) ? -2 : -1
  next if parts.length + ti < 1
  mapped = REMAP.fetch(parts[ti], parts[ti])
  next unless valid_targets[mapped]
  parts[ti] = mapped
  rejoined = parts.join(',')
  next if rejoined == 'GEOIP,CN,国内直连'
  upstream_rules << rejoined
end

append_rules = [
  'GEOSITE,cn,国内直连',
  'GEOSITE,private,国内直连',
  'GEOIP,CN,国内直连',
  'GEOIP,private,国内直连,no-resolve',
  'MATCH,兜底分流'
]

data['proxies'] = proxies
data['proxy-groups'] = groups
data['etag-support'] = true
upstream_providers = data['rule-providers'].is_a?(Hash) ? data['rule-providers'] : {}
data['rules'] = prepend_rules + service_rules + upstream_rules + append_rules
data['unified-delay'] = true
data['tcp-concurrent'] = true
data['geodata-mode'] = true

# DNS 与 Sniffer 加固（兼容 Tailscale、既有银行 Fake-IP 过滤并防止 DoH 死锁）
data['dns'] ||= {}
dns = data['dns']
dns['enable'] = true
dns['respect-rules'] = true
dns['default-nameserver'] = ['223.5.5.5', '119.29.29.29']
dns['proxy-server-nameserver'] = ['https://doh.pub/dns-query', 'https://dns.alidns.com/dns-query', '223.5.5.5']
dns['nameserver'] = ['https://doh.pub/dns-query', 'https://dns.alidns.com/dns-query', '223.5.5.5', '119.29.29.29']
dns['fallback'] = ['https://dns.cloudflare.com/dns-query#默认代理', 'https://dns.google/dns-query#默认代理']
dns['fallback-filter'] = {
  'geoip' => true,
  'geoip-code' => 'CN',
  'ipcidr' => ['240.0.0.0/4', '0.0.0.0/32']
}
dns['nameserver-policy'] ||= {}
dns['nameserver-policy']['+.ts.net'] = ['100.100.100.100#DIRECT']
dns['nameserver-policy']['+.tailscale.com'] = ['223.5.5.5', '119.29.29.29']
dns['nameserver-policy']['+.tailscale.io'] = ['223.5.5.5', '119.29.29.29']
dns['nameserver-policy']['geosite:cn,private,apple-cn'] = ['https://doh.pub/dns-query', 'https://dns.alidns.com/dns-query']
dns['nameserver-policy']['+.apple.com'] = ['https://doh.pub/dns-query', 'https://dns.alidns.com/dns-query']
dns['nameserver-policy']['+.icloud.com'] = ['https://doh.pub/dns-query', 'https://dns.alidns.com/dns-query']

dns['fake-ip-filter'] ||= []
[
  '+.ts.net', '+.tailscale.com', '+.tailscale.io',
  '+.lan', '+.local', 'captive.apple.com', '+.push.apple.com'
].each do |d|
  dns['fake-ip-filter'] << d unless dns['fake-ip-filter'].include?(d)
end

data['sniffer'] = {
  'enable' => true,
  'parse-pure-ip' => true,
  'force-dns-mapping' => true,
  'sniff' => {
    'HTTP' => { 'ports' => [80, '8080-8880'], 'override-destination' => true },
    'TLS' => { 'ports' => [443, 8443] },
    'QUIC' => { 'ports' => [443, 8443] }
  },
  'skip-domain' => ['Mijia Cloud', '+.push.apple.com', '+.oray.com', '+.sunlogin.net', '+.ts.net']
}

# 只丢弃不再被引用的上游 rule-providers（订阅或 OpenClash 自定义规则合并进来的）。
# 仍被 rules 里的 RULE-SET、或 dns.fake-ip-filter / nameserver-policy 里的 rule-set: 引用的
# 必须保留，否则引用悬空，Mihomo 会直接拒绝加载整份配置（Core Start Failed）。
referenced_providers = []
Array(data['rules']).each do |r|
  parts = r.to_s.split(',')
  referenced_providers << parts[1].to_s.strip if parts.length >= 3 && parts[0].to_s.strip.upcase == 'RULE-SET'
end
policy_keys = dns['nameserver-policy'].is_a?(Hash) ? dns['nameserver-policy'].keys : []
[Array(dns['fake-ip-filter']), policy_keys].each do |list|
  list.each { |s| referenced_providers << Regexp.last_match(1) if s.to_s.match(/\Arule-set:(.+)\z/i) }
end
kept_providers = upstream_providers.select { |name, _| referenced_providers.include?(name) }
data['rule-providers'] = kept_providers.merge(rule_providers)

File.write(config_path, YAML.dump(data))
puts "[openclash-override] ok: proxies=#{proxies.size}, groups=#{groups.size}, rules=#{data['rules'].size}, " \
     "providers=#{data['rule-providers'].size} (kept upstream: #{kept_providers.keys.join(', ')})"
