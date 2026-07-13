#!/usr/bin/env python3
import re

ANSI = re.compile(r'\x1b\[[0-9;]*m')
TARGET = re.compile(r'^\[ VIO \] VisualDegrad:')

def main():
    in_file  = 'normal_lap65.log'   # 原始日志
    out_file = 'clean.log'      # 过滤后结果

    # 1. 原来的“VisualDegrad:”行
    target1 = re.compile(r'^\[ VIO \] VisualDegrad:')
    # 2. 带 [VIO] 且含 rot=…deg trans=…cm 的行
    target2 = re.compile(r'\[VIO\].*rot=\d+\.\d+deg\s+trans=\d+\.\d+cm')

    with open(in_file, 'r', encoding='utf8', errors='ignore') as fin, \
         open(out_file, 'w', encoding='utf8') as fout:

        for raw in fin:
            line = ANSI.sub('', raw.rstrip('\r\n'))
            if target1.match(line) or target2.search(line):
                fout.write(line + '\n')

    print(f'>>> 已生成 {out_file}，共输出干净行数请自行 wc -l 查看')

if __name__ == '__main__':
    main()
