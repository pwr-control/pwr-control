% doc_run.m - simulations of single_phase_afe for the note single_phase_afe_power_decoupling rev. 01.
%
% The five runs of the note were made with this script on MATLAB R2026b, model of modelization-and-control dev
% 3bec8f9 (foundations_of_power_electronics/single_phase_afe_with_active_power_decoupling), 1.25 s, about 8 min each.
% The script changes block parameters in memory and never saves the model.
%
% Environment variables (the script runs init_model, which clears the workspace, so the settings travel this way):
%   DOC_CASE       case name, see below (default sym)
%   DOC_MODEL_DIR  model folder (default: the one of a modelization-and-control clone next to this repository); give
%                  each MATLAB its own copy of the folder when several cases run at the same time
%                  (the cache of each case goes to DOC_OUT_DIR/cache_<case>)
%   DOC_OUT_DIR    folder for res_<case>.mat and run_<case>.log (default: ../sim_data next to this script)
% Example, from a shell, one MATLAB per case:
%   matlab -batch "setenv('DOC_CASE','sym_v1_dist'); setenv('DOC_MODEL_DIR','C:\scratch\model_v1'); run('<this folder>\doc_run.m')"
%
% Cases (both buffer halves 7.2 mF, the design value, in every case):
%   sym            balancing variant 1 (MATLAB Function np_balancing_ctrl), no disturbance
%   sym_v1_dist    variant 1, u1 - u2 = 100 V at t = 0 and 1 kOhm across the lower half (with its 10 kOhm bleeder)
%   sym_v0_dist    same disturbance, variant 0 (dclink_balancing: PI on (u1 - u2)*sign(lpf(i)), tau_i = 20 ms)
%   sym_v0_tau_ts  as sym_v0_dist with the current filter tau_i = ts (one sample of delay only)
%   sym_open       same disturbance, variant 0 with kp = ki = 0 (no balancing at all)
% The results are read by ../single_phase_afe_switching_results.py.

dr.here = fileparts(mfilename('fullpath'));
dr.case_name = getenv('DOC_CASE'); if isempty(dr.case_name), dr.case_name = 'sym'; end
dr.model_dir = getenv('DOC_MODEL_DIR');
if isempty(dr.model_dir)
    % default: the model folder of a modelization-and-control clone next to the repositories-documentation clone
    dr.model_dir = fullfile(dr.here, '..', '..', '..', '..', 'modelization-and-control', ...
        'foundations_of_power_electronics', 'single_phase_afe_with_active_power_decoupling');
end
dr.out_dir = getenv('DOC_OUT_DIR'); if isempty(dr.out_dir), dr.out_dir = fullfile(dr.here, '..', 'sim_data'); end
if ~exist(dr.out_dir, 'dir'), mkdir(dr.out_dir); end
addpath(dr.here);                          % np_log_port
setappdata(0, 'doc_run', dr);              % init_model clears the workspace: keep the settings outside it
diary(fullfile(dr.out_dir, ['run_' dr.case_name '.log'])); diary on
fprintf('MATLAB %s, case %s, model folder %s\n', version, dr.case_name, dr.model_dir);
Simulink.fileGenControl('set', 'CacheFolder', fullfile(dr.out_dir, ['cache_' dr.case_name]), ...
    'CodeGenFolder', fullfile(dr.out_dir, ['cache_' dr.case_name]), 'createDir', true);
cd(dr.model_dir);
init_model;                                 % clears the workspace and opens the model
dr = getappdata(0, 'doc_run');

dv0 = 0; R_bottom = 10e3; variant = 1;
switch dr.case_name
    case 'sym'
    case 'sym_v1_dist'
        dv0 = 100; R_bottom = 1e3;
    case 'sym_v0_dist'
        dv0 = 100; R_bottom = 1e3; variant = 0;
    case 'sym_v0_tau_ts'
        dv0 = 100; R_bottom = 1e3; variant = 0;
        param.afe.ctrl.balancing.tau_i = param.glb_time.ts_afe;
    case 'sym_open'
        dv0 = 100; R_bottom = 1e3; variant = 0;
        param.afe.ctrl.balancing.kp = 0;
        param.afe.ctrl.balancing.ki = 0;
    otherwise
        error('doc_run: unknown case %s', dr.case_name);
end
param.afe.variant.balancing_mfcn = variant;
fprintf('=== case %s: dv0 %g V, R_bottom %g Ohm, balancing variant %d, tau_i %g s, kp %g, ki %g\n', dr.case_name, ...
    dv0, R_bottom, variant, param.afe.ctrl.balancing.tau_i, param.afe.ctrl.balancing.kp, param.afe.ctrl.balancing.ki);
buf = [model '/dclink_buffer_ctrl/dclink_buffer'];
dpd = [model '/single_phase_inverter/single phase inverter control/single_phase_inverter_ctrl/dclink_power_decoupling'];
set_param([buf '/Capacitor1'], 'c', '2*param.afe.buffer.C');      % lower half as the upper one (design value)
set_param([buf '/Capacitor'], 'vc', sprintf('param.afe.buffer.udc_ref/2 + %g', dv0/2));
set_param([buf '/Capacitor1'], 'vc', sprintf('param.afe.buffer.udc_ref/2 - %g', dv0/2));
set_param([buf '/Resistor1'], 'R', sprintf('%g', R_bottom));
fprintf('Capacitor c = %s, Capacitor1 c = %s\n', get_param([buf '/Capacitor'], 'c'), get_param([buf '/Capacitor1'], 'c'));

% the two buffer halves are not logged by the model: log them here, with the signals of the ripple loop and of the
% neutral-point balancing
np_log_port([buf '/PS-Simulink Converter2'], 1, 'u1_buffer', 10);
np_log_port([buf '/PS-Simulink Converter3'], 1, 'u2_buffer', 10);
np_log_port([dpd '/dclink_decoupling_ctrl/alphabeta2dq'], 1, 'ripple_d', 1);
np_log_port([dpd '/dclink_decoupling_ctrl/alphabeta2dq'], 2, 'ripple_q', 1);
np_log_port([dpd '/dclink_decoupling_ctrl/dq_vector_pi'], 1, 'ripple_ud', 1);
np_log_port([dpd '/dclink_decoupling_ctrl/dq_vector_pi'], 2, 'ripple_uq', 1);
if variant == 1
    mlf = [dpd '/dclink_balancing_mfcn/np_balancing_ctrl'];
    np_log_port(mlf, 1, 'm12_balancing', 1);
    np_log_port(mlf, 2, 'c_cm', 1);
    np_log_port(mlf, 4, 'i_req', 1);
else
    np_log_port([dpd '/dclink_balancing'], 1, 'm12_balancing', 1);
end
set_param(model, 'SignalLogging', 'on', 'SignalLoggingName', 'logsout');

t0 = tic;
simOut = sim(model, 'ReturnWorkspaceOutputs', 'on');
fprintf('simulation wall time %.1f s\n', toc(t0));

r = struct();
r.case_name = dr.case_name; r.dv0 = dv0; r.R_bottom = R_bottom; r.variant = variant;
dec = 10;                                   % plant signals at 10 us
r.t = simOut.get('time_tc_sim'); r.t = r.t(1:dec:end);
r.udc = simOut.get('dclink_voltage_sim'); r.udc = r.udc(1:dec:end);
r.ub = simOut.get('udc_buffer_sim'); r.ub = r.ub(1:dec:end);
r.ib = simOut.get('i_buffer_sim'); r.ib = r.ib(1:dec:end);
r.iph = simOut.get('inverter_current_output_sim'); r.iph = r.iph(1:dec:end);
ig = simOut.get('ig_abc_sim'); if size(ig, 1) < size(ig, 2), ig = ig.'; end
r.ig = ig(1:dec:end, :);
ug = simOut.get('ug_abc_sim'); if size(ug, 1) < size(ug, 2), ug = ug.'; end
r.ug = ug(1:dec:end, :);
r.ts = simOut.get('time_ts_inv_sim');
r.m_buf = simOut.get('dclink_buffer_current_ctrl_out_sim');
r.i_ac_ref = simOut.get('dclink_buffer_ac_voltage_ctrl_out_sim');
r.i_dc_ref = simOut.get('dclink_buffer_dc_voltage_ctrl_out_sim');
r.i_ref = simOut.get('dclink_buffer_voltage_ctrl_out_sim');
r.udc_pu = simOut.get('udc_pu_sim_mod1');
r.id_ref = simOut.get('id_pu_ref_sim');
logs = simOut.logsout;
for k = 1:logs.numElements
    e = logs.getElement(k);
    v = e.Values;
    r.log.(e.Name).t = v.Time;
    r.log.(e.Name).x = squeeze(v.Data);
end
save(fullfile(dr.out_dir, ['res_' dr.case_name '.mat']), '-struct', 'r', '-v7');
fprintf('saved res_%s.mat\n', dr.case_name);
u1 = r.log.u1_buffer.x; u2 = r.log.u2_buffer.x; tu = r.log.u1_buffer.t;
for w = [0.3 0.35; 0.45 0.5; 0.6 0.65; 1.2 1.25].'
    s = tu >= w(1) & tu < w(2);
    fprintf('u1 - u2 mean %.2f V (%.2f-%.2f s), pk-pk %.1f V; buffer %.1f..%.1f V\n', mean(u1(s) - u2(s)), w(1), w(2), ...
        max(u1(s) - u2(s)) - min(u1(s) - u2(s)), min(u1(s) + u2(s)), max(u1(s) + u2(s)));
end
diary off
rmappdata(0, 'doc_run');
