# /etc/lulu/rules.json을 생성하는 nix 설정.
# 실제로 사용할 때는 Rules -> Import 해서 로드해서 쓰면 됨.
# import 하면 nix에서 관리되지 않는 규칙은 사라지므로 `scripts/lulu-rules.py diff` 로 빠진거 체크해서 여기에 채워넣을것.
# Lulu는 아래 설정으로 유지한다, 이건 nix로 관리가 안되므로 손으로 해놔야 함.
#   - Passive Mode 및 Allow Installed Applications: 비활성화
#   - Allow DNS Traffic 및 Allow Apple Programs (graylist에 없는 Apple 프로세스는 기본적으로 허용) 활성화
{ config, lib, pkgs, inputs, ... }:

let
  hm = config.home-manager.users.${config.system.primaryUser};
  tfCache = "${hm.programs.zsh.sessionVariables.TF_PLUGIN_CACHE_DIR}/registry.terraform.io";

  companyFile = "/Volumes/Work/github/macos-nix/private/company.nix";
  company = lib.genAttrs [ "domains" "vault" "llmGateway" "sshHosts" "proxmox" ] (_: [ ])
    // lib.optionalAttrs (builtins ? currentSystem && builtins.pathExists companyFile) (import companyFile);

  # 특정 포트만 허용하고 싶을 경우 onPort로 래핑해서 쓰면 됨. 기본적으로 dest를 str로 적으면 모든 포트를 허용한다.
  # DNS 53 포트는 lulu 기본 설정으로 허용되므로 굳이 명시 안해도 됨.
  onPort = port: map (addr: { inherit addr; port = toString port; });

  # NOTE: 구식 go로 빌드된 바이너리는 IP를 스스로 resolve 한 다음 요청에 사용하므로 아래처럼 직접 적어줘야 한다...
  net = rec {
    private = [ "10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" ];
    tailscale = [ "100.64.0.0/10" ];
    linkLocal = [ "169.254.0.0/16" ]; # EC2 IMDS 등

    # https://ip-ranges.amazonaws.com/ip-ranges.json 기준으로 접속한적 있는 대역만 추출하였음.
    aws = [
      "*.amazonaws.com"
      # ap-northeast-1
      "3.5.152.0/21" # S3
      "3.112.0.0/14"
      "13.158.0.0/15"
      "13.192.0.0/16"
      "13.196.0.0/14"
      "16.15.54.0/23" # S3
      "16.15.56.0/23" # S3
      "16.15.58.0/23" # S3
      "16.76.0.0/16"
      "18.176.0.0/15"
      "18.180.0.0/15"
      "18.183.0.0/16"
      "35.71.114.0/24" # DynamoDB
      "35.72.0.0/13"
      "43.206.0.0/15"
      "52.68.0.0/15"
      "52.194.0.0/15"
      "52.196.0.0/14"
      "54.64.0.0/15"
      "54.92.0.0/17"
      "54.95.0.0/16"
      "54.199.0.0/16"
      "54.248.0.0/15"
      "57.180.0.0/14"
      # ap-northeast-2
      "3.36.0.0/14"
      "43.200.0.0/14"
      "54.116.0.0/15"
      "54.180.0.0/15"
      # ap-south-1
      "3.5.208.0/22" # S3
      "3.5.212.0/23" # S3
      "3.6.0.0/15"
      "13.200.0.0/15"
      "13.202.0.0/15"
      "13.204.0.0/14"
      "13.232.0.0/14"
      "15.206.0.0/15"
      "16.4.0.0/16"
      "43.204.0.0/15"
      # ap-southeast-1
      "18.138.0.0/15"
      "47.128.0.0/14"
      "52.74.0.0/16"
      # ap-southeast-5
      "43.216.0.0/15"
      # us-east-1
      "13.216.0.0/13"
      "44.192.0.0/11"
      "52.119.196.0/22"
      "54.239.16.0/20"
      "209.54.176.0/21"
      # us-west-2
      "18.246.0.0/16"
      "32.184.0.0/13"
      "34.208.0.0/12"
      "35.80.0.0/12"
      "44.224.0.0/11"
      "50.112.0.0/16"
      "52.24.0.0/14"
      "52.32.0.0/14"
      "52.36.0.0/14"
      "54.202.0.0/15"
      "184.32.0.0/14"
      # 여러 리전
      "52.219.0.0/16" # S3
    ];

    # https://api.github.com/meta
    github = [
      "github.com"
      "*.github.com"
      "*.github.io"
      "*.githubusercontent.com"
      "20.200.245.245/32" # api.github.com
      "20.200.245.247/32" # github.com
      "185.199.108.0/22" # GitHub Pages, raw.githubusercontent.com
      "2606:50c0::/32"
    ];

    # https://www.gstatic.com/ipranges/goog.json
    google = [ "34.3.0.0/23" "34.128.0.0/10" "104.154.0.0/15" "142.250.0.0/15" "172.217.0.0/16" "2600:1900::/29" ];

    # https://api.fastly.com/public-ip-list
    fastly = [ "151.101.0.0/16" ];

    datadog = [ "*.datadoghq.com" "3.224.0.0/12" "2600:1f18::/33" ];

    companyDomains = company.domains;

    pypi = [ "pypi.org" "*.pythonhosted.org" ];
    registries = [ "*.docker.io" "*.docker.com" "ghcr.io" "quay.io" "*.quay.io" ];

    k8sApi = private ++ aws;
    helmRepos = github ++ [ "*.jetstack.io" "*.jenkins.io" "strimzi.io" ];
  };

  # Apple 프로그램과 Developer ID 로 서명된 프로그램은 서명 정보가 key가 된다.
  signed = key: path: allow: { inherit key path allow; };

  anywhere = [ "*" ];

  # adhoc 서명인 경우 파일 경로를 key로 사용한다.
  bin = path: allow: { key = path; inherit path allow; };
  tfProvider = { source, versions, suffix ? "", allow }:
    map (v: bin "${tfCache}/${source}/${v}/darwin_arm64/terraform-provider-${baseNameOf source}_v${v}${suffix}" allow) versions;

  terminal = [
    (bin "${lib.getBin pkgs.curl}/bin/curl" (net.aws ++ net.github ++ net.pypi ++ net.companyDomains ++ company.llmGateway ++ net.registries ++ [
      "*.agilebits.com"
      "*.alicek106.com"
      "*.alicek106.net"
      "*.amazon.com"
      "*.apple.com"
      "d1gc1bnn2pl98e.cloudfront.net"
      "*.datadoghq.com"
      "browser-intake-datadoghq.com"
      "*.hashicorp.com"
      "*.jenkins.io"
      "*.keycloak.org"
      "*.openai.com"
      "openjdk.org"
      "*.openjdk.org"
      "*.openssh.org"
      "*.oracle.com"
      "*.rust-lang.org"
      "*.terraform.io"
      "antifilter.download"
      "iptoasn.com"
      "kubernetes.io"
    ] ++ onPort 80 (net.tailscale ++ [ "192.168.0.0/16" ])))

    # gcloud, vaultctx 등이 쓰는 파이썬 스크립트
    (bin pkgs.python312.interpreter (net.github ++ net.pypi ++ net.companyDomains ++ company.llmGateway ++ [
      "*.anthropic.com"
      "*.databricks.com"
      "*.datadoghq.com"
      "*.googleapis.com"
      "*.openai.com"
      "sentry.io"
      "example.com"
      "example.org"
      "httpbin.org"
    ]))

    # aws cli 가 쓰는 파이썬 경로
    (bin pkgs.awscli2.python.interpreter (net.aws ++ net.pypi ++ [ "*.amazon.com" "*.google.com" "*.googleapis.com" "*.googleusercontent.com" ]))

    (bin "${pkgs.uv}/bin/uv" (net.pypi ++ [ "*.astral.sh" ]))
    (bin "${pkgs.nodejs-slim}/bin/node" (net.github ++ [ "*.npmjs.org" ]))
    (bin "${pkgs.go}/share/go/bin/go" [ "*.golang.org" "*.googleapis.com" ])
    (bin "${pkgs.docker}/libexec/docker/docker" net.registries)
    (bin "${pkgs.docker-buildx}/libexec/docker/cli-plugins/docker-buildx" net.registries)
    (bin "${pkgs.globalping-cli}/bin/globalping" net.fastly)
    (bin "${pkgs.gh}/bin/.gh-wrapped" (net.github ++ [ "*.windows.net" ]))
    (bin "${lib.getBin pkgs.openssl}/bin/openssl" net.companyDomains)
    (bin "${pkgs.unstable.codex}/bin/codex" (net.github ++ [ "chatgpt.com" "*.chatgpt.com" "*.openai.com" "*.oaiusercontent.com" ]))
    (bin "${pkgs.postgresql_17}/bin/psql" (onPort 5432 [ "*.alicek106.net" "*.amazonaws.com" ]))
    (bin "${pkgs.tfswitch}/bin/tfswitch" [ "*.hashicorp.com" "66.33.60.0/24" ]) # AMAZON-02, ip-ranges.json 에는 없는 대역
    (bin "${pkgs.ssm-session-manager-plugin}/bin/session-manager-plugin" net.aws)
    (bin "${pkgs.vault}/bin/vault" (net.private ++ net.companyDomains))
    (bin "${pkgs.unstable.databricks-cli}/bin/databricks" [ "*.databricks.com" ])
    (bin "${pkgs.wireguard-go}/bin/wireguard-go" (onPort 10000 (net.private ++ [ "52.196.0.0/14" ]))) # WireGuard 서버 (EC2 ap-northeast-1)
    (bin "${hm.programs.git.package}/libexec/git-core/git-remote-http" [ "*.alicek106.net" ])
    (bin "${pkgs.kubectl}/bin/kubectl" net.k8sApi)
    (bin "${pkgs.kubectx}/bin/kubens" net.k8sApi)
    (bin "${pkgs.kubeseal}/bin/kubeseal" net.k8sApi)
    (bin "${pkgs.istioctl}/bin/istioctl" net.k8sApi)
    (bin "${pkgs.stern}/bin/stern" net.k8sApi)
    (bin "${pkgs.kubernetes-helm}/bin/helm" (net.k8sApi ++ net.helmRepos))
    (bin "${inputs.keycloak2aws.packages.${pkgs.stdenv.hostPlatform.system}.kc2aws}/bin/kc2aws" net.aws)

    # determinate nix
    # 만약 determinate를 업데이트하면 경로가 바뀔텐데 그 때는 이걸 수정해야 함..
    # 참고로 determinate nix는 determinate-nixd가 직접 설치하기 때문에 경로를 직접 넣어줘야 한다.
    (bin "/nix/store/gmmx7wb3cn242da8dpx0214pf9hgm2si-determinate-nix-3.24.2/bin/nix" (net.github ++ [ "*.determinate.systems" "flakehub.com" "*.flakehub.com" "*.nixos.org" ]))

    (signed "systems.determinate.determinate-nixd:Developer ID Application: Determinate Systems, Inc. (X3JQ4VPJZ6)" "/usr/local/bin/determinate-nixd" ([ "*.determinate.systems" ] ++ onPort 80 net.linkLocal))
    (signed "terraform:Developer ID Application: Hashicorp, Inc. (D38WU7D763)" "${hm.home.homeDirectory}/.tfswitch/terraform" (net.aws ++ net.github ++ [ "*.hashicorp.com" "*.terraform.io" "*.opentofu.org" ]))

    # graylist 에 있는 Apple 프로그램. rule이 있으면 Allow Apple Programs 설정과 관계없이 새 dest마다 허가를 받도록 만든다.
    (signed "com.apple.curl" "/usr/bin/curl" (net.github ++ [ "*.mac-stats.com" ]))
    (signed "com.apple.nc" "/usr/bin/nc" (onPort 5432 [ "*.alicek106.net" "*.amazonaws.com" ] ++ onPort 43 [ "*.cymru.com" ] ++ onPort 22 net.tailscale))
    (signed "com.apple.ssh" "/usr/bin/ssh" (onPort 22 (net.private ++ net.tailscale ++ [ "*.alicek106.net" "github.com" "nixos-alicek106" ] ++ company.sshHosts)))
    (signed "com.apple.whois" "/usr/bin/whois" (onPort 43 anywhere))
  ];

  tfProviders = lib.concatMap tfProvider [
    { source = "hashicorp/aws"; suffix = "_x5"; allow = net.aws ++ onPort 80 net.linkLocal; versions = [ "3.51.0" "3.76.1" "4.5.0" "4.32.0" "4.53.0" "4.67.0" "5.8.0" "5.37.0" "5.53.0" "5.92.0" "5.100.0" "6.14.1" "6.18.0" "6.39.0" "6.49.0" "6.53.0" "6.56.0" "6.62.0" "6.66.0" "6.67.0" "6.70.0" "6.73.0" "6.74.0" "6.75.0" ]; }
    { source = "hashicorp/tls"; suffix = "_x5"; allow = net.aws; versions = [ "3.1.0" "3.4.0" "4.1.0" "4.2.1" "4.3.0" "4.4.0" "4.4.1" "4.4.2" ]; } # EKS OIDC 인증서 조회
    { source = "hashicorp/kubernetes"; suffix = "_x4"; allow = net.k8sApi; versions = [ "1.13.4" ]; }
    { source = "hashicorp/kubernetes"; suffix = "_x5"; allow = net.k8sApi; versions = [ "2.17.0" "2.26.0" "2.38.0" "3.5.0" "3.6.0" ]; }
    # helm 프로바이더 2.x 는 Go 1.24 미만으로 빌드되어 IP만 보이므로 차트 저장소의 Google 대역이 필요하다.
    { source = "hashicorp/helm"; suffix = "_x5"; allow = net.k8sApi ++ net.helmRepos ++ net.google; versions = [ "2.8.0" "2.17.0" ]; }
    { source = "hashicorp/helm"; suffix = "_x5"; allow = net.k8sApi ++ net.helmRepos; versions = [ "3.0.2" "3.3.0" ]; }
    { source = "hashicorp/http"; suffix = "_x5"; allow = net.github; versions = [ "3.4.0" "3.5.0" "3.6.0" "3.6.1" "3.6.2" "3.6.3" ]; }
    { source = "hashicorp/vault"; suffix = "_x4"; allow = net.private ++ company.vault; versions = [ "2.21.0" "3.3.1" ]; }
    { source = "hashicorp/vault"; suffix = "_x5"; allow = net.private ++ company.vault; versions = [ "3.13.0" "3.21.0" "3.25.0" "4.2.0" "4.4.0" "4.8.0" "5.2.1" "5.4.0" "5.6.0" "5.7.0" "5.9.0" "5.10.1" "5.11.0" "5.12.0" "5.13.0" "5.14.0" ]; }
    { source = "alekc/kubectl"; allow = net.k8sApi; versions = [ "2.1.3" "2.4.1" "3.0.1" "3.0.3" ]; }
    { source = "gavinbunney/kubectl"; allow = net.k8sApi; versions = [ "1.14.0" ]; }
    { source = "datadog/datadog"; allow = net.datadog; versions = [ "2.23.0" "3.59.1" "3.72.0" "3.79.0" "3.82.0" "3.84.0" "3.85.0" "3.88.0" "3.91.0" ]; }
    { source = "integrations/github"; allow = net.github; versions = [ "6.6.0" "6.11.1" "6.12.1" "6.13.0" ]; }
    { source = "keycloak/keycloak"; allow = company.vault; versions = [ "5.6.0" "5.7.0" "5.8.0" "5.9.0" "5.10.0" "5.11.0" ]; }
    { source = "bpg/proxmox"; allow = onPort 8006 company.proxmox; versions = [ "0.107.0" ]; }
    { source = "foltik/vyos"; allow = net.private; versions = [ "0.3.4" ]; }
  ];

  nixApps = "/Applications/Nix Apps";
  apps = map (app: app anywhere) [
    (signed "com.anthropic.claude-code:Developer ID Application: Anthropic PBC (Q6L2SF6YDW)" "${pkgs.unstable.claude-code}/bin/.claude-wrapped")
    (bin "${pkgs.dbeaver-bin}/Applications/dbeaver.app/Contents/MacOS/.dbeaver-wrapped")
    (signed "com.brave.Browser:Developer ID Application: Brave Software, Inc. (KL8N8XSYF4)" "/Applications/Brave Browser.app")
    (signed "com.brave.Browser.helper:Developer ID Application: Brave Software, Inc. (KL8N8XSYF4)" "/Applications/Brave Browser.app")
    (signed "com.google.Chrome:Developer ID Application: Google LLC (EQHXZ8M8AV)" "/Applications/Google Chrome.app")
    (signed "com.google.Chrome.helper:Developer ID Application: Google LLC (EQHXZ8M8AV)" "/Applications/Google Chrome.app")
    (signed "com.google.GoogleUpdater:Developer ID Application: Google LLC (EQHXZ8M8AV)" "/Applications/Google Chrome.app")
    (signed "com.operasoftware.Opera.helper:Developer ID Application: Opera Software AS (A2P9LX4JPN)" "/Applications/Opera.app")
    (signed "com.operasoftware.Installer.Opera:Developer ID Application: Opera Software AS (A2P9LX4JPN)" "/Applications/Opera.app")
    (signed "com.operasoftware.opera_autoupdate:Developer ID Application: Opera Software AS (A2P9LX4JPN)" "/Applications/Opera.app")
    (signed "com.tinyspeck.slackmacgap:Developer ID Application: SLACK TECHNOLOGIES L.L.C. (BQR82RBBHL)" "${nixApps}/Slack.app")
    (signed "com.tinyspeck.slackmacgap.helper:Developer ID Application: SLACK TECHNOLOGIES L.L.C. (BQR82RBBHL)" "${nixApps}/Slack.app")
    (bin "${nixApps}/Slack.app/Contents/Frameworks/Electron Framework.framework/Versions/A/Helpers/chrome_crashpad_handler")
    (signed "com.kakao.KakaoTalkMac" "/Applications/KakaoTalk.app")
    (signed "com.microsoft.VSCode:Developer ID Application: Microsoft Corporation (UBF8T346G9)" "${nixApps}/Visual Studio Code.app")
    (signed "com.microsoft.VSCode.helper:Developer ID Application: Microsoft Corporation (UBF8T346G9)" "${nixApps}/Visual Studio Code.app")
    (signed "vsce-sign:Developer ID Application: Microsoft Corporation (UBF8T346G9)" "${nixApps}/Visual Studio Code.app")
    (signed "com.microsoft.rdc.macos" "/Applications/Windows App.app")
    (signed "jp.co.celsys.CLIPSTUDIO:Developer ID Application: CELSYS,Inc. (8MATQ43PD5)" "/Applications/CLIP STUDIO 1.5/CLIP STUDIO.app")
    (signed "jp.co.celsys.CLIPSTUDIOPAINT:Developer ID Application: CELSYS,Inc. (8MATQ43PD5)" "/Applications/CLIP STUDIO 1.5/App/CLIP STUDIO PAINT.app")
    (signed "in.sinew.Enpass-Desktop.App:Developer ID Application: Enpass Technologies Private Limited (7ADB8CC6TF)" "/Applications/Enpass.app")
    (signed "io.tailscale.ipn.macos.network-extension" "/Applications/Tailscale.app")
    (signed "com.unicorn-soft.unicornhttpsformac" "/Applications/Unicorn HTTPS.app")
    (signed "com.unicorn-soft.unicornhttpsformac.packetTunnelForMac" "/Applications/Unicorn HTTPS.app")
    (signed "org.libreoffice.script:Developer ID Application: The Document Foundation (7P5S3ZLCN7)" "${nixApps}/LibreOffice.app")
    (signed "com.objective-see.lulu.app:Developer ID Application: Objective-See, LLC (VBG97UB4TA)" "/Applications/LuLu.app")
    (signed "com.stonerl.Thaw:Developer ID Application: Toni Foerster (456BPWQ6U5)" "${nixApps}/Thaw.app")
    (signed "com.stonerl.Thaw.MenuBarCaptureService:Developer ID Application: Toni Foerster (456BPWQ6U5)" "${nixApps}/Thaw.app")
    (signed "org.sparkle-project.DownloaderService:Developer ID Application: Marcel Dierkes (5KESHV9W85)" "${nixApps}/KeepingYouAwake.app")
    (bin "${nixApps}/Stats.app")
    (signed "com.wacom.UpgradeHelper:Developer ID Application: Wacom Technology Corp. (EG27766DY7)" "/Applications/Wacom Tablet.localized/.Tablet/UpgradeHelper.app")
    (signed "com.wacom.wacomtablet:Developer ID Application: Wacom Technology Corp. (EG27766DY7)" "/Applications/Wacom Tablet.localized/.Tablet/WacomTabletDriver.app")
  ];

  # LuLu가 처음 설치될 때 생성되는 기본 rule. 이 rule(type 0)이 import 파일에 들어 있어야
  # LuLu가 기존 규칙을 합치지 않고 전부 교체한다.
  defaults = map (path: { key = "com.apple.${baseNameOf path}"; inherit path; type = 0; allow = anywhere; }) [
    "/usr/libexec/trustd"
    "/sbin/mount_nfs"
    "/System/Library/PrivateFrameworks/ApplePushService.framework/apsd"
    "/usr/bin/sntp"
    "/usr/libexec/mount_url"
    "/usr/sbin/ocspd"
    "/usr/sbin/automount"
    "/System/Library/PrivateFrameworks/HelpData.framework/Versions/A/Resources/helpd"
    "/System/Library/PrivateFrameworks/AssistantServices.framework/Versions/A/Support/assistantd"
    "/usr/sbin/mDNSResponder"
  ];

  # LuLu import 형식: { "<key>": [ 규칙, ... ] }
  sub = builtins.substring;
  uuidOf = s: let h = lib.toUpper (builtins.hashString "sha256" s); in "${sub 0 8 h}-${sub 8 4 h}-${sub 12 4 h}-${sub 16 4 h}-${sub 20 12 h}";
  addrType = a: if lib.hasInfix "/" a then 2 else if a != "*" && lib.hasInfix "*" a then 3 else 0;
  toRules = p: map
    (d:
      let dest = if builtins.isString d then { addr = d; port = "*"; } else d;
      in {
        inherit (p) key path;
        name = baseNameOf p.path;
        uuid = uuidOf "${p.key}|${dest.addr}|${dest.port}";
        endpointAddr = dest.addr;
        endpointPort = dest.port;
        isEndpointAddrRegex = addrType dest.addr;
        type = p.type or 3;
        scope = 0;
        action = 1; # 허용
      })
    p.allow;

  rules = lib.mapAttrs (_: lib.unique) (builtins.groupBy (r: builtins.unsafeDiscardStringContext r.key) (lib.concatMap toRules (terminal ++ tfProviders ++ apps ++ defaults)));
in
{
  environment.etc."lulu/rules.json".source = (pkgs.formats.json { }).generate "lulu-rules.json" rules;
}
