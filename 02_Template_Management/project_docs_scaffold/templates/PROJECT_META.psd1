@{
    # 本工程使用的芯片平台。派生视图按这个字段分组。
    #
    # 聚合脚本（脚本仓 CC-GIT-MAX/Automated_Script 的
    # 03_Helper_Libraries\aggregate_known_issues_ps1）读本文件，
    # 把本工程的 docs\KNOWN_ISSUES.md 归到 shared\chips\<芯片>\ 派生视图。
    # 归属写在本仓里，随仓入库 —— 别人 clone 后跑聚合脚本能得到同样的分组。
    #
    # 写一个芯片名即可；本工程同时跑在多颗芯片上时写多个：
    #     Chip = @('GD32A511', 'YTM32B1MD1')
    #
    # 删掉这个字段或写空数组 = 本工程暂未声明归属，
    # 它的条目会进 shared\unclassified\（未归类视图），
    # **不会污染任何芯片视图**。
    # （下面这行的占位符会被替换成完整的数组字面量：@('A') / @('A','B') / @()）
    Chip = {{CHIP}}
}
