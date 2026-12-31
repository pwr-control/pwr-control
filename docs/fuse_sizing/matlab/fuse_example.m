%FUSE_EXAMPLE  Worked example of the guide "Fuses for the protection of semiconductors".
%
%   Put on the MATLAB path the folder library/foundation/semiconductors of pwr-control/library, with
%   fuse_lib.slx, and run this script. It
%     1. takes the data of the circuit and the values read from the datasheet of the fuse;
%     2. checks the fuse by hand: when it melts and how much I2t it lets through;
%     3. finds the parameters of the block fuse with fuse.fuse_fit;
%     4. builds the model fuse_example_model (source, R, L, fuse), runs it and compares the results.
%   For another circuit or another fuse change the first two sections and run it again. The model stays
%   in memory, open when MATLAB has its desktop; nothing is saved.
%
%   In the workspace after the run: p, the parameters of the block; largest and smallest, the results of
%   the two short circuits, each with .hand and .block. The model has the values of the largest fault:
%   change p, or the values in the workspace of the model, and run it again from its window.

%% 1. Circuit: line-to-line short circuit at the terminals of a thyristor bridge
f       = 50;            % frequency [Hz]
Un      = 690;           % rated voltage of the transformer, line to line [V]
S       = 1000e3;        % rated power of the transformer [VA]
vcc     = 0.06;          % its short-circuit voltage
er      = 0.01;          % the resistive part of it: load losses over the rated power
Sk_min  = 100e6;         % smallest short-circuit power of the network upstream [VA]
I2t_scr = 1.28e6;        % thyristor: I2t for a half-wave of 10 ms [A^2*s]
angle   = 0;             % start of the short circuit, degrees after the zero of the voltage

I_tr = S/(sqrt(3)*Un);                               % rated current of the transformer [A]
pf   = er/vcc;                                       % power factor of the short circuit
E    = 1.1*Un;                                       % highest voltage [V]
Ip   = sqrt(3)/2*I_tr*1.1/(0.9*vcc);                 % largest fault: +10 % voltage, -10 % impedance [A]
Emin = 0.9*Un;                                       % lowest voltage [V]
Ipmin = sqrt(3)/2*I_tr*0.9/(1.1*vcc + S/Sk_min);     % smallest fault: the opposite, and the network [A]

%% 2. Fuse: values read from the datasheet (FX-1000, a fuse with invented data)
In      = 1000;          % rated current [A]
I2t_pre = 210e3;         % pre-arcing I2t [A^2*s]
I2t_tot = 1.3e6;         % total I2t at the rated voltage, 1000 V [A^2*s]
K       = 0.75;          % factor of the total I2t for the working voltage E
U_peak  = 1630;          % peak arc voltage at the working voltage E [V]
P       = 190;           % power loss at the rated current [W]
% time-current curve: melting time [s], current [A RMS]
t = [0.1 0.3 1 2 3 5 7 10 20 40 70 100 300 1e3 3e3 1e4 3e4 1e5 3e5 1e6]*1e-3;
I = [46 27 15.9 12.3 10.75 9.25 8.5 7.9 7.1 6.5 6.15 5.95 5.3 4.55 3.85 3.15 2.6 2.1 1.8 1.6]*1e3;

%% 3. Parameters of the block
p = fuse.fuse_fit(In, I2t_pre, K*I2t_tot, E, P, t, I);
fprintf('\nParameters of the block (p)\n');
fprintf('  In    = %g A\n  R     = %.3g Ohm\n', p.In, p.R);
fprintf('  a     = [%s]\n', strtrim(sprintf('%.3g ', p.a)));
fprintf('  tau   = [%s] s\n', strtrim(sprintf('%.3g ', p.tau)));
fprintf('  U_arc = %.0f V\n', p.U_arc);
fprintf('  largest error of the fit: %.1f %% of the current\n', 100*p.err);

%% 4. Model, short circuits, comparison
mdl = 'fuse_example_model';
build_model(mdl);
smallest.hand  = by_hand(Emin, Ipmin, pf, f, angle, t, I, 0.85*U_peak);
smallest.block = run_model(mdl, Emin, Ipmin, pf, f, angle, 0.03);
largest.hand   = by_hand(E, Ip, pf, f, angle, t, I, 0.85*U_peak);
largest.block  = run_model(mdl, E, Ip, pf, f, angle, 0.012);

fprintf('\nLargest fault: %.0f V, %.2f kA\n%-34s %10s %10s\n', E, Ip/1e3, '', 'by hand', 'block');
compare('  melting time [ms]', '%10.2f', 1e3, largest, 'tm');
compare('  current at the melting [kA]', '%10.1f', 1e-3, largest, 'im');
compare('  end of the arc [ms]', '%10.2f', 1e3, largest, 'tc');
compare('  pre-arcing I2t [1000 A^2*s]', '%10.0f', 1e-3, largest, 'W_pre');
compare('  total I2t [1000 A^2*s]', '%10.0f', 1e-3, largest, 'W_tot');
limit = I2t_scr*sqrt(min(largest.hand.tc/10e-3, 1));                 % shorter than 10 ms: less I2t
fprintf('%-34s %10.0f\n', '  limit of the thyristor', 1e-3*limit);
fprintf('\nSmallest fault: %.0f V, %.2f kA\n', Emin, Ipmin/1e3);
compare('  melting time [ms]', '%10.2f', 1e3, smallest, 'tm');
if usejava('desktop')
    show(largest, limit);
    open_system(mdl);
end

% ================================================================================== local functions
function h = by_hand(E, Ip, pf, f, angle, t, I, U_arc)
%BY_HAND  The fuse melts when the RMS value of the current from the start of the fault meets the
%   time-current curve; then the arc holds the constant voltage U_arc until the current is zero.
    w  = 2*pi*f;
    Z  = E/Ip;
    R  = pf*Z;
    X  = sqrt(Z^2 - R^2);
    L  = X/w;
    th = angle*pi/180;
    ph = atan2(X, R);
    dt = 1e-6;
    x  = (dt:dt:0.04).';
    i  = sqrt(2)*Ip*(sin(w*x + th - ph) - sin(th - ph)*exp(-R/L*x));
    W  = cumtrapz([0; x], [0; i.^2]);
    I_start = sqrt(W(2:end)./x);                                     % RMS value from the start
    I_curve = exp(interp1(log(t), log(I), log(max(x, t(1)))));
    k = find(I_start >= I_curve, 1);
    assert(~isempty(k), 'by_hand: the fuse does not melt in %g ms', 1e3*x(end));
    h = struct('tm', x(k), 'im', abs(i(k)), 'W_pre', W(k + 1), 'tc', NaN, 'W_tot', NaN, 't', x(1:k), 'i', i(1:k));
    s = sign(i(k));
    j = h.im;
    n = k;
    while j > 0                                                      % arc: L*di/dt = u - R*i - U_arc
        j = j + dt/L*(s*sqrt(2)*E*sin(w*n*dt + th) - R*j - U_arc);
        n = n + 1;
        h.t(end + 1, 1) = n*dt;
        h.i(end + 1, 1) = s*max(j, 0);
        assert(n*dt < 0.1, 'by_hand: the arc voltage %g V does not clear the fault', U_arc);
    end
    h.tc = n*dt;
    h.W_tot = trapz([0; h.t], [0; h.i.^2]);
end

function build_model(mdl)
%BUILD_MODEL  Source, R, L and the fuse in a loop; output M of the fuse to the workspace. The parameters of
%   the fuse come from p, in the MATLAB workspace; those of the circuit from the workspace of the model.
    if bdIsLoaded(mdl)
        close_system(mdl, 0);
    end
    new_system(mdl);
    lib = 'fl_lib/Electrical/Electrical ';
    source = add_block([lib 'Sources/AC Voltage Source'], [mdl '/Source'], 'amp', 'Epk', 'shift', 'angle', ...
        'frequency', 'f', 'Position', [140 165 180 205]);
    r = add_block([lib 'Elements/Resistor'], [mdl '/R'], 'R', 'R', 'Position', [230 80 270 100]);
    l = add_block([lib 'Elements/Inductor'], [mdl '/L'], 'l', 'L', 'Position', [320 80 360 100]);
    load_system('fuse_lib');
    b = find_system('fuse_lib', 'SearchDepth', 1, 'Type', 'block');
    x = add_block(b{1}, [mdl '/Fuse'], 'In', 'p.In', 'R', 'p.R', 'a', 'p.a', 'tau', 'p.tau', ...
        'U_arc', 'p.U_arc', 'Position', [420 40 500 140]);
    g = add_block([lib 'Elements/Electrical Reference'], [mdl '/Reference'], 'Position', [150 300 170 320]);
    c = add_block('nesl_utility/Solver Configuration', [mdl '/Solver'], 'Position', [50 135 90 165]);
    s = add_block('nesl_utility/PS-Simulink Converter', [mdl '/M_ps'], 'Position', [540 5 570 25]);
    add_block('simulink/Sinks/To Workspace', [mdl '/M'], 'VariableName', 'M', 'SaveFormat', 'Structure With Time', ...
        'Position', [620 0 680 30]);
    left  = @(q) subsref(get_param(q, 'PortHandles'), substruct('.', 'LConn'));
    right = @(q) subsref(get_param(q, 'PortHandles'), substruct('.', 'RConn'));
    [fp, fn, fM] = fuse_ports(x);
    ref = [left(g) right(g)];
    sol = [left(c) right(c)];
    connect = @(a, b) add_line(mdl, a, b, 'autorouting', 'on');
    connect(left(source), left(r));
    connect(right(r), left(l));
    connect(right(l), fp);
    connect(right(source), ref(1));
    add_line(mdl, [get_param(fn, 'Position'); 520 90; 520 250; 160 250]);         % back to the source
    connect(sol(1), left(source));
    connect(fM, left(s));
    connect('M_ps/1', 'M/1');
    set_param(mdl, 'Solver', 'daessc', 'RelTol', '1e-5', 'MaxStep', '1e-5');
end

function [hp, hn, hM] = fuse_ports(blk)
%FUSE_PORTS  Ports of the fuse by their place: p on the left, n on the right, M on the top.
    ph = get_param(blk, 'PortHandles');
    q  = [ph.LConn(:); ph.RConn(:)];
    xy = cell2mat(get_param(q, 'Position'));
    [~, kl] = min(xy(:, 1));
    [~, kr] = max(xy(:, 1));
    hp = q(kl);
    hn = q(kr);
    hM = q(setdiff(1:3, [kl kr]));
end

function d = run_model(mdl, E, Ip, pf, f, angle, tstop)
%RUN_MODEL  Runs a short circuit; the results are read from the output M of the fuse.
    Z = E/Ip;
    q = get_param(mdl, 'ModelWorkspace');
    assignin(q, 'Epk', sqrt(2)*E);
    assignin(q, 'f', f);
    assignin(q, 'angle', angle);
    assignin(q, 'R', pf*Z);
    assignin(q, 'L', sqrt(1 - pf^2)*Z/(2*pi*f));
    set_param(mdl, 'StopTime', num2str(tstop));
    out = sim(mdl, 'ReturnWorkspaceOutputs', 'on');
    d.t = out.M.time;
    d.M = reshape(out.M.signals.values, 7, []).';   % one row for each instant: state, i, v, w, I2t, arc I2t, energy
    km  = find(d.M(:, 1) >= 1, 1);
    kc  = find(d.M(:, 1) >= 2, 1);
    assert(~isempty(kc), 'fuse_example: the fuse does not clear the fault in %g ms', 1e3*tstop);
    d.tm = d.t(km);
    d.tc = d.t(kc);
    d.im = abs(d.M(km, 2));
    d.W_tot = d.M(end, 5);
    d.W_pre = d.M(end, 5) - d.M(end, 6);
    d.E_arc = d.M(end, 7);
end

function compare(what, form, k, r, x)
    fprintf(['%-34s ' form ' ' form '\n'], what, k*r.hand.(x), k*r.block.(x));
end

function show(r, limit)
%SHOW  Current, voltage and heating of the fuse, I2t against the limit of the thyristor.
    figure('Name', 'fuse_example');
    x = 1e3*r.block.t;
    name = {'current [kA]', 'voltage [kV]', 'heating, melts at 1', 'I^2t [1000 A^2s]'};
    y = [1e-3*r.block.M(:, 2), 1e-3*r.block.M(:, 3), r.block.M(:, 4), 1e-3*r.block.M(:, 5)];
    for k = 1:4
        subplot(4, 1, k);
        plot(x, y(:, k), 'k');
        hold on;
        grid on;
        ylabel(name{k});
    end
    plot(x([1 end]), 1e-3*limit*[1 1], 'k--');
    xlabel('time [ms]');
    subplot(4, 1, 1);
    plot(1e3*r.hand.t, 1e-3*r.hand.i, 'k:');
    legend('block', 'by hand');
end
