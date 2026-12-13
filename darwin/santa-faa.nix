# allowlist에 없는 프로세스가 특정 디렉터리에 접근하면 /var/db/santa/santa.log 에 기록함.
# path 끝에 / 를 붙이면 해당 디렉터리 ls는 허용하되 파일 접근은 차단한다.
{ config, lib, pkgs, inputs, ... }:

let
  home = config.users.users.${config.system.primaryUser}.home;
  hmUser = config.home-manager.users.${config.system.primaryUser};
  appSupport = "${home}/Library/Application Support";

  # profile로 사용될 파일이 존재하는 경로.
  policyPath = "/etc/santa/faa-policy.plist";

  # nix 바이너리는 ad-hoc 서명이라 TeamID 가 없으므로 실행 파일 경로로 지정.
  # 이렇게 하면 nix 업데이트로 인해 경로가 바뀌어도 알아서 갱신됨.
  nixBin = path: { BinaryPath = path; };
  appleBin = id: { SigningID = id; PlatformBinary = true; };
  teamId = id: { TeamID = id; };

  # auditOnly = false 이면 검사한 뒤 접근을 차단한다. true이면 검사 후 audit log만 쌓음.
  # isPrefix = true면 paths로 들어온 값들을 prefix로 갖는 모든 경로들에 대해 검사한다. false면 exact match만 검사함.
  watch = { paths, processes ? [ ], auditOnly ? true, isPrefix ? true }: {
    Paths = map (p: { Path = p; IsPrefix = isPrefix; }) paths;
    Options = {
      RuleType = "PathsWithAllowedProcesses";
      AllowReadAccess = false; # read하는 것도 기본적으로 allow하지 않는다. 즉, read 하는 동작도 기본적으로 검사 및 audit를 수행.
      AuditOnly = auditOnly;
    };
    Processes = processes;
  };

  # 셸에 aws profile, kubecontext를 표시하기 위해 ~/.aws, ~/.kube를 읽으므로 명시적인 allow 필요
  starship = nixBin "${hmUser.programs.starship.package}/bin/starship";

  # hashicorp app 빌드 team ID. https://www.hashicorp.com/en/trust/security 참고.
  hashicorp = teamId "D38WU7D763";

  # macos xproject (악성코드 검사 도구)
  xprotect = map appleBin [ "com.apple.XProtectFramework.plugins.MRTv3" "com.apple.XProtectFramework.plugins.Pirrit" ];

  # NOTE: 테라폼 프로바이더는 정식으로 app 서명이 된 것이 아닌 adhoc 서명이라서, 서명 기반으로 허용하는 것이 불가능함
  # 따라서 플러그인 캐시의 버전 별 정확한 경로를 적어줘야 한다.
  # 아쉽게도 BinaryPath는 glob을 지원하지 않아서, 새 프로바이더 버전을 init upgrade 하면서 받았다면 여기에 손으로 추가해줘야 함.
  tfProviders = { source, versions }:
    map
      (v: {
        BinaryPath = "${hmUser.programs.zsh.sessionVariables.TF_PLUGIN_CACHE_DIR}/registry.terraform.io/${source}/${v}/darwin_arm64/terraform-provider-${baseNameOf source}_v${v}";
      })
      versions;

  watchItems = {
    SshKeys = watch {
      paths = [ "${home}/.ssh/id_*" "${home}/.ssh/*.pem" ];
      isPrefix = false;
      auditOnly = false;
      processes = map appleBin [ "com.apple.ssh" "com.apple.ssh-add" "com.apple.ssh-agent" "com.apple.ssh-keygen" "com.apple.scp" "com.apple.sftp" ] ++ xprotect;
    };

    AwsCredentials = watch {
      paths = [ "${home}/.aws/credentials" "${home}/.aws/cli/" "${home}/.aws/login/" "${home}/Library/Caches/awsctx/" ];
      auditOnly = false;
      processes = map nixBin [
        "${pkgs.saml2aws}/bin/saml2aws"
        pkgs.awscli2.python.interpreter # awscli는 python wrapper라서 파이썬 스크립트로 간주된다..
        "${inputs.keycloak2aws.packages.${pkgs.stdenv.hostPlatform.system}.kc2aws}/bin/kc2aws"
      ]
      ++ [ starship hashicorp ]
      ++ xprotect;
    };

    GcloudCredentials = watch {
      paths = [ "${home}/.config/gcloud/" "${home}/gcp.devsgcp.json" ];
      auditOnly = false;
      processes = map nixBin [
        pkgs.python312.interpreter # gcloud는 파이썬이다..
        "${pkgs.google-cloud-sdk.components."gke-gcloud-auth-plugin-darwin-arm"}/google-cloud-sdk/bin/gke-gcloud-auth-plugin"
      ];
    };

    VaultTokens = watch {
      paths = [ "${home}/.vaultctx/tokens.json" "${home}/.vault-token" ];
      auditOnly = false;
      processes = map nixBin [
        "${pkgs.vault}/bin/vault"
        pkgs.python312.interpreter # vaultctx가 파이썬으로 구현되어 있다
      ];
    };

    KubeConfig = watch {
      paths = [ "${home}/.kube/config" ];
      auditOnly = false;
      processes = map nixBin [
        "${pkgs.kubectl}/bin/kubectl"
        "${pkgs.kubernetes-helm}/bin/helm"
        "${pkgs.kubectx}/bin/kubectx"
        "${pkgs.kubectx}/bin/kubens"
        "${pkgs.kubeseal}/bin/kubeseal"
        "${pkgs.istioctl}/bin/istioctl"
        "${pkgs.stern}/bin/stern"
        "${pkgs.k3d}/bin/k3d"
        "${pkgs.kubectl-view-secret}/bin/kubectl-view_secret"
        "${pkgs.kubectl-sniff}/bin/kubectl-sniff"
        "${pkgs.argo-rollouts}/bin/kubectl-argo-rollouts"
        "${pkgs.cmctl}/bin/cmctl"
      ] ++ [ starship hashicorp ]
      ++ tfProviders { source = "alekc/kubectl"; versions = [ "2.0.2" "2.0.3" "2.0.4" "2.1.3" "2.1.5" "2.1.6" "2.2.0" "2.3.1" "2.4.0" "2.4.1" "3.0.1" "3.0.3" ]; }
      ++ tfProviders { source = "gavinbunney/kubectl"; versions = [ "1.14.0" ]; };
    };

    Teleport = watch {
      paths = [ "${home}/.tsh" ];
      auditOnly = false;
      processes = [ (nixBin "${pkgs.teleport_17.client}/bin/.tsh-wrapped") ];
    };

    DockerConfig = watch {
      paths = [ "${home}/.docker/config.json" ];
      auditOnly = false;
      processes = map nixBin [
        "${pkgs.docker}/libexec/docker/docker"
        "${pkgs.docker-compose}/libexec/docker/cli-plugins/docker-compose"
        "${pkgs.kubernetes-helm}/bin/helm"
      ] ++ [ hashicorp ];
    };

    TerraformCloud = watch {
      paths = [ "${home}/.terraform.d/credentials.tfrc.json" ];
      auditOnly = false;
      processes = [ hashicorp ];
    };

    Databricks = watch {
      paths = [ "${home}/.databricks" "${home}/.databrickscfg" ];
      auditOnly = false;
      processes = [ (nixBin "${pkgs.unstable.databricks-cli}/bin/databricks") ];
    };

    WireGuard = watch {
      paths = [ "/usr/local/etc/wireguard/" ];
      auditOnly = false;
      processes = [ (nixBin "${pkgs.bashNonInteractive}/bin/bash") ]; # wg-quick은 bash 파이프로 wg에 넘기는 스크립트임
    };

    Perforce = watch {
      paths = [ "${home}/.p4tickets" ];
      processes = [ (nixBin "${lib.getBin pkgs.p4}/bin/p4") ];
    };

    Codex = watch {
      paths = [ "${home}/.codex/auth.json" ];
      auditOnly = false;
      processes = [ (nixBin "${pkgs.unstable.codex}/bin/codex") ];
    };

    LoginKeychain = watch {
      paths = [ "${home}/Library/Keychains" ];
      processes = map appleBin [ "com.apple.securityd" "com.apple.secd" ];
    };

    Chrome = watch {
      paths = map (f: "${appSupport}/Google/Chrome/${f}") [ "*/Cookies" "*/Login Data" "*/Web Data" "Local State" ];
      processes = [ (teamId "EQHXZ8M8AV") ];
    };

    ShellHistory = watch {
      paths = [ "${home}/.zsh_history" ];
      processes = map appleBin [ "com.apple.zsh" "com.apple.bash" ] ++ map nixBin [
        "${pkgs.zsh}/bin/zsh"
      ];
    };
  };

  policy = {
    Version = builtins.substring 0 8 (builtins.hashString "sha256" (builtins.toJSON watchItems));
    WatchItems = watchItems;
  };

  # NOTE: profile 바꾼 뒤에는 nix switch 하고 나서 "open /etc/santa/santa.mobileconfig" 할 것
  profile = {
    PayloadType = "Configuration";
    PayloadVersion = 1;
    PayloadScope = "System";
    PayloadIdentifier = "com.alicek106.dotfiles.santa";
    PayloadUUID = "93566013-A9E2-458B-9AD8-51BF10BF7F6E";
    PayloadDisplayName = "Santa (dotfiles)";
    PayloadContent = [{
      PayloadType = "com.northpolesec.santa";
      PayloadVersion = 1;
      PayloadIdentifier = "com.alicek106.dotfiles.santa.config";
      PayloadUUID = "476A944E-BD31-4DE7-BFBD-52EEC6A24ACA";
      PayloadDisplayName = "Santa configuration";
      # NOTE: santa는 프로세스 실행에 대한 제어도 할 수 있는데, 이 값을 1로 하면 실행에 대한 차단은 안하고 그냥 검사 audit 로그만 남긴다.
      ClientMode = 1;
      FileAccessPolicyPlist = policyPath;
      FileAccessPolicyUpdateIntervalSec = 60;
      # NOTE: santa에서는 except 문법이 없어서 Fork. Exit를 제외한 나머지를 일일이 손으로 넣어주었다.
      # Fork & Exit는 대부분의 audit 기록을 차지하지만 실제로 쓸모는 없음
      Telemetry = [
        "Execution"
        "Close"
        "Rename"
        "Unlink"
        "Link"
        "ExchangeData"
        "Disk"
        "Bundle"
        "Allowlist"
        "FileAccess"
        "CodesigningInvalidated"
        "LoginWindowSession"
        "LoginLogout"
        "ScreenSharing"
        "OpenSSH"
        "Authentication"
        "Clone"
        "Copyfile"
        "GatekeeperOverride"
        "LaunchItem"
        "TCCModification"
        "XProtect"
        "ProcSuspendResume"
        "NetworkActivity"
        "DNSActivity"
      ];
    }];
  };

  toPlist = lib.generators.toPlist { escape = true; };
in
{
  environment.etc."santa/faa-policy.plist".text = toPlist policy;
  environment.etc."santa/santa.mobileconfig".text = toPlist profile;
}
