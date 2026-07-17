# test

## rundll32 无参数后门分析

针对「`rundll32` 进程无参数、疑似被注入后门」场景的防御向资产：

- [分析报告](docs/rundll32-no-args-injection.md)
- [Sigma 规则](detections/sigma/proc_rundll32_no_cmdline.yml)
- [KQL 狩猎查询](detections/queries/hunt-rundll32-no-args.kql)
- [主机排查脚本](detections/scripts/Investigate-Rundll32NoArgs.ps1)
