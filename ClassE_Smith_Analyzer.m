function results = ClassE_Smith_Analyzer(model_name)
% CLASSE_SMITH_ANALYZER (Live View Version)
% - 시뮬레이션 진행 중 Simulink 모델 창을 열어 동작 상태 확인 가능
% - 'SimulationMode', 'normal' 옵션으로 Display 블록 업데이트 보장
% - SDI 자동 저장 및 GUI 기능 포함
%
% 사용법: results = ClassE_Smith_Analyzer('Simulink모델명')

    %% 1. 파라미터 설정 및 초기화
    Z0 = 50;  % 기준 임피던스
    
    L_sweep = [1.0e-6, 1.5e-6, 2e-6]; 
    R_sweep = [0.6, 2.4, 4.2];                
    
    var_list = {'freq_out', '주파수 (Frequency)'; ...
                'P_DC_filter', '입력 전력 (Input Power)'; ...
                'Gamma_Filter', '감마값 (Gamma)'; ...
                'V_ZVS', 'ZVS 전압 (V_zvs)'; ...
                'V_pk_sample', '스위치 피크 전압 (V_pk)'; ...
                'measured_delay_out', '지연 시간 (Delay)'};

    % [SDI 초기화]
    Simulink.sdi.clear;

    % [중요] 시뮬레이션 전 Simulink 모델 창을 엽니다.
    % 이미 열려있다면 맨 앞으로 가져옵니다.
    if ~bdIsLoaded(model_name)
        load_system(model_name);
    end
    open_system(model_name);

    %% 2. 시뮬레이션 실행 루프
    total_runs = length(L_sweep) * length(R_sweep);
    
    results = struct('L', [], 'R', [], 'Z', [], ...
                     'freq_out', [], 'P_DC_filter', [], 'Gamma_Filter', [], ...
                     'V_ZVS', [], 'V_pk_sample', [], 'measured_delay_out', []); 
    
    count = 1;
    fprintf('=== [%s] 시뮬레이션 시작 (총 %d회) ===\n', model_name, total_runs);
    fprintf('=== 결과는 Simulation Data Inspector(SDI)에 자동 저장됩니다. ===\n');
    
    % Waitbar 위치를 화면 구석으로 이동 (Simulink 가리지 않게)
    h_wait = waitbar(0, '시뮬레이션 진행 중...', 'Position', [20 20 250 50]);

    for i = 1:length(L_sweep)
        for j = 1:length(R_sweep)
            
            L_val = L_sweep(i);
            R_val = R_sweep(j);
            
            % 변수 할당
            assignin('base', 'L_actual', L_val);
            assignin('base', 'R_actual', R_val);
            
            try
                % [핵심 수정] SimulationMode를 'normal'로 지정해야
                % Display 블록이나 Scope가 실시간으로 움직이는 것을 볼 수 있습니다.
                simOut = sim(model_name, 'SimulationMode', 'normal');
            catch ME
                close(h_wait);
                error('시뮬레이션 실패! 모델명과 변수 설정을 확인하세요.\n%s', ME.message);
            end
            
            % SDI 등록 ('vars' 사용)
            runName = sprintf('Run %d: L=%.2fuH, R=%d', count, L_val*1e6, R_val);
            Simulink.sdi.createRun(runName, 'vars', simOut);
            
            % ----------------------------------------------------
            % 데이터 추출
            current_freq = get_last_val(simOut, 'freq_out');
            if current_freq == 0, current_freq = 1; end
            omega_run = 2 * pi * current_freq;
            
            results(count).L = L_val;
            results(count).R = R_val;
            results(count).Z = R_val + 1i * omega_run * L_val; 
            results(count).freq_out = current_freq;
            
            results(count).P_DC_filter        = get_last_val(simOut, 'P_DC_filter');
            results(count).Gamma_Filter       = get_last_val(simOut, 'Gamma_Filter');
            results(count).V_ZVS              = get_last_val(simOut, 'V_ZVS');
            results(count).V_pk_sample        = get_last_val(simOut, 'V_pk_sample');
            results(count).measured_delay_out = get_last_val(simOut, 'measured_delay_out');
            
            if abs(results(count).V_ZVS - results(count).Gamma_Filter) < 1e-9 && results(count).V_ZVS ~= 0
                 fprintf('[경고] Run %d: V_ZVS와 Gamma 값이 동일합니다.\n', count);
            end
            
            waitbar(count/total_runs, h_wait, sprintf('Run %d/%d 완료', count, total_runs));
            count = count + 1;
        end
    end
    close(h_wait);
    fprintf('=== 모든 시뮬레이션 완료 ===\n');

    %% 3. GUI 창 생성
    create_gui(results, Z0, var_list);
end

%% [GUI 생성 함수]
function create_gui(results, Z0, var_list)
    hFig = figure('Name', 'Class-E Smith Chart Analyzer (SDI Connected)', ...
                  'NumberTitle', 'off', ...
                  'Color', 'w', ...
                  'Position', [100, 100, 1000, 600]);
    
    hPanel = uipanel('Parent', hFig, 'Position', [0, 0, 0.25, 1], ...
                     'Title', '제어 패널', 'FontSize', 11, 'BackgroundColor', 'w');
                 
    uicontrol('Parent', hPanel, 'Style', 'text', 'String', '1. 변수 선택', ...
              'Units', 'normalized', 'Position', [0.05, 0.92, 0.9, 0.05], ...
              'BackgroundColor', 'w', 'FontSize', 10, 'FontWeight', 'bold', 'HorizontalAlignment', 'left');

    uicontrol('Parent', hPanel, 'Style', 'listbox', ...
              'Units', 'normalized', 'Position', [0.05, 0.55, 0.9, 0.37], ...
              'String', var_list(:, 2), ...
              'FontSize', 11, ...
              'Callback', @(src, event) update_plot(src, results, Z0, var_list, hFig));

    uicontrol('Parent', hPanel, 'Style', 'text', 'String', '2. 파형 상세 분석', ...
              'Units', 'normalized', 'Position', [0.05, 0.45, 0.9, 0.05], ...
              'BackgroundColor', 'w', 'FontSize', 10, 'FontWeight', 'bold', 'HorizontalAlignment', 'left');
          
    uicontrol('Parent', hPanel, 'Style', 'text', 'String', '모든 파형은 SDI에 저장되었습니다.', ...
              'Units', 'normalized', 'Position', [0.05, 0.38, 0.9, 0.05], ...
              'BackgroundColor', 'w', 'FontSize', 9, 'HorizontalAlignment', 'left');

    uicontrol('Parent', hPanel, 'Style', 'pushbutton', ...
              'String', 'Simulation Data Inspector 열기', ...
              'Units', 'normalized', 'Position', [0.05, 0.3, 0.9, 0.08], ...
              'FontSize', 11, 'FontWeight', 'bold', 'BackgroundColor', [1 0.9 0.6], ...
              'Callback', @(src, event) Simulink.sdi.view); 

    hAx = axes('Parent', hFig, 'Position', [0.3, 0.1, 0.65, 0.8]);
    hFig.UserData.hAx = hAx; 
    
    dummySrc.Value = 1;
    update_plot(dummySrc, results, Z0, var_list, hFig);
end

%% [그래프 업데이트 콜백]
function update_plot(src, results, Z0, var_list, hFig)
    idx = src.Value;
    fieldName = var_list{idx, 1};
    fieldTitle = var_list{idx, 2};
    
    hAx = hFig.UserData.hAx;
    axes(hAx); cla(hAx); hold(hAx, 'on');

    theta = linspace(0, 2*pi, 300);
    plot(hAx, cos(theta), sin(theta), 'k', 'LineWidth', 1.2, 'HitTest', 'off'); 
    plot(hAx, [-1, 1], [0, 0], 'k', 'LineWidth', 0.5, 'HitTest', 'off');
    
    r_vals = [0.5, 1, 2];
    for r = r_vals
        cx = r / (r + 1); radius = 1 / (r + 1);
        plot(hAx, cx + radius*cos(theta), radius*sin(theta), 'Color', [0.7 0.7 0.7], 'LineStyle', ':', 'HitTest', 'off');
    end
    
    x_vals = [0.5, 1, 2, -0.5, -1, -2];
    for x = x_vals
        cx = 1; cy = 1/x; radius = 1/abs(x);
        if x > 0, ang = linspace(pi, 1.5*pi + atan(x), 100); 
        else,     ang = linspace(0.5*pi - atan(abs(x)), pi, 100); end
        xp = cx + radius*cos(ang); yp = cy + radius*sin(ang);
        valid = (xp.^2 + yp.^2) <= 1.001;
        plot(hAx, xp(valid), yp(valid), 'Color', [0.7 0.7 0.7], 'LineStyle', ':', 'HitTest', 'off');
    end
    
    text(hAx, -1.15, 0, 'Short', 'FontSize', 8, 'HitTest', 'off');
    text(hAx, 1.05, 0, 'Open', 'FontSize', 8, 'HitTest', 'off');
    axis(hAx, 'equal'); axis(hAx, [-1.2 1.2 -1.2 1.2]); axis(hAx, 'off');
    
    all_Z = [results.Z];
    all_vals = [results.(fieldName)];
    gamma = (all_Z - Z0) ./ (all_Z + Z0);
    
    scatter(hAx, real(gamma), imag(gamma), 150, all_vals, 'filled', ...
            'MarkerEdgeColor', 'k', 'Tag', 'DataPoints');
    
    c_min = min(all_vals); c_max = max(all_vals);
    if c_min >= c_max  
        if abs(c_min) < 1e-12, caxis(hAx, [-1, 1]); 
        else, offset = abs(c_min) * 0.1; caxis(hAx, [c_min - offset, c_max + offset]); end
    else
        caxis(hAx, [c_min, c_max]);
    end
    colormap(hAx, jet);
    
    title(hAx, sprintf('Result: %s', fieldTitle), 'FontSize', 14, 'Interpreter', 'none');
    c = colorbar(hAx); c.Label.String = fieldTitle;
    
    dcm_obj = datacursormode(hFig);
    set(dcm_obj, 'Enable', 'on');
    set(dcm_obj, 'UpdateFcn', @(obj, event_obj) cursor_callback(obj, event_obj, results, fieldName));
end

%% [커서 콜백]
function output_txt = cursor_callback(~, event_obj, res, fieldName)
    idx = event_obj.DataIndex;
    L_val = res(idx).L;
    R_val = res(idx).R;
    target_val = res(idx).(fieldName);
    freq_val = res(idx).freq_out;
    
    output_txt = { ...
        ['Run Index: ', num2str(idx)], ...
        ['Freq: ', num2str(freq_val/1e6, '%.3f'), ' MHz'], ...
        ['L: ', num2str(L_val*1e6, '%.2f'), ' uH'], ...
        ['R: ', num2str(R_val), ' Ohm'], ...
        ['----------------'], ...
        [fieldName, ': '], ...
        [num2str(target_val, '%.4g')] ...
    };
end

%% [값 추출 함수]
function val = get_last_val(simOut, varName)
    existing_vars = simOut.who; 
    if ismember(varName, existing_vars)
        dataObj = simOut.(varName);
        if isa(dataObj, 'timeseries')
            val = dataObj.Data(end);
        else
            val = dataObj(end);
        end
    else
        val = 0;
    end
end