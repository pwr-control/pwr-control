function np_log_port(blk, port, name, decimation)
% Turn on signal logging of one output port of a block (custom name, optional decimation).
ph = get_param(blk, 'PortHandles');
set_param(ph.Outport(port), 'DataLogging', 'on', 'DataLoggingNameMode', 'Custom', 'DataLoggingName', name);
if decimation > 1
    set_param(ph.Outport(port), 'DataLoggingDecimateData', 'on', 'DataLoggingDecimation', num2str(decimation));
end
end
