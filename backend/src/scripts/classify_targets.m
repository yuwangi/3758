% =========================================================================
% classify_targets.m
% 读取TXT格式的观测数据（序号、时间、载频、脉宽、PRI、经度、纬度、高度），
% 基于载频/脉宽/PRI的关联，将不同目标区分开，并将结果写回TXT（最后一列为分类ID）。
% 兼容 Octave，容器中通过 `octave -qf` 调用。
% 使用方法（容器内）：
%   classify_targets('/data/input.txt','/data/output.txt', 1e5, 0.5, 1.0)
% 若第三至五个参数为空或 NaN，将采用自动阈值（按特征范围的 10%）。
% =========================================================================
function classify_targets(inputFile, outputFile, freqTol, pwTol, priTol)
  % 参数校验
  if nargin < 2
    error('必须提供输入与输出文件路径');
  end
  if ~exist(inputFile, 'file')
    error(['输入文件不存在: ', inputFile]);
  end

  % 读取文本数据：期望 8 列（整数/字符串/浮点），空白分隔
  % 格式：观测序号(int) 观测时间(str) 载频(float) 脉宽(float) PRI(float) 经度(float) 纬度(float) 高度(float)
  fid = fopen(inputFile, 'r');
  if fid == -1
    error('无法打开输入文件');
  end

  idx = [];
  tstr = {};
  fc = [];
  pw = [];
  pri = [];
  lon = [];
  lat = [];
  alt = [];

  % 逐行解析，提升健壮性
  while true
    ln = fgetl(fid);
    if ~ischar(ln), break; end
    ln = strtrim(ln);
    if isempty(ln), continue; end
    parts = strsplit(ln);
    if numel(parts) < 8
      % 可能是表头或非法行，跳过
      continue;
    end
    try
      idx(end+1,1) = str2double(parts{1});
      tstr{end+1,1} = parts{2};
      fc(end+1,1) = str2double(parts{3});
      pw(end+1,1) = str2double(parts{4});
      pri(end+1,1) = str2double(parts{5});
      lon(end+1,1) = str2double(parts{6});
      lat(end+1,1) = str2double(parts{7});
      alt(end+1,1) = str2double(parts{8});
    catch
      % 跳过无法解析的行
    end
  end
  fclose(fid);

  n = numel(idx);
  if n == 0
    error('没有有效观测数据');
  end

  % 特征矩阵
  X = [fc pw pri];
  % 自动阈值：按各维范围的 10%
  rngs = max(X) - min(X);
  autoTol = 0.10 .* rngs;

  % 容差设置
  if nargin < 3 || isnan(freqTol), freqTol = autoTol(1); end
  if nargin < 4 || isnan(pwTol),   pwTol   = autoTol(2); end
  if nargin < 5 || isnan(priTol),  priTol  = autoTol(3); end

  % 简单增量关联：按三维容差匹配到已有簇，否则新建簇
  labels = zeros(n,1);
  centroids = []; % 每簇质心
  counts = [];    % 每簇样本数
  k = 0;
  for i = 1:n
    xi = X(i,:);
    assigned = false;
    for c = 1:k
      mu = centroids(c,:);
      if abs(xi(1)-mu(1)) <= freqTol && abs(xi(2)-mu(2)) <= pwTol && abs(xi(3)-mu(3)) <= priTol
        % 归入簇 c, 更新质心（增量）
        labels(i) = c;
        counts(c) = counts(c) + 1;
        centroids(c,:) = centroids(c,:) + (xi - centroids(c,:)) ./ counts(c);
        assigned = true;
        break;
      end
    end
    if ~assigned
      % 新簇
      k = k + 1;
      labels(i) = k;
      if size(centroids,1) < k
        centroids = [centroids; xi];
        counts = [counts; 1];
      else
        centroids(k,:) = xi;
        counts(k) = 1;
      end
    end
  end

  % 写出：与输入格式一致，最后一列追加分类结果
  fout = fopen(outputFile, 'w');
  if fout == -1
    error(['无法写入输出文件: ', outputFile]);
  end
  % 可选：写入表头
  fprintf(fout, '序号 时间 载频 脉宽 PRI 经度 纬度 高度 分类ID\n');
  for i = 1:n
    fprintf(fout, '%d %s %.6f %.6f %.6f %.6f %.6f %.6f %d\n', ...
      idx(i), tstr{i}, fc(i), pw(i), pri(i), lon(i), lat(i), alt(i), labels(i));
  end
  fclose(fout);
end

