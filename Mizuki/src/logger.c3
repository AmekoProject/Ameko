// SPDX-License-Identifier: MPL-2.0

module mizuki::log;

alias LogCallback = fn void(LogLevel, char*);
LogCallback logger @local = null;

constset LogLevel : CInt
{
	TRACE = 0,
	DEBUG = 1,
	INFO  = 2,
	WARN  = 3,
	ERROR = 4,
}

fn void set_callback(LogCallback callback)
{
	logger = callback;
	debug("Logger callback set");
}

fn void trace(String msg)
{
	if (logger) logger(TRACE, msg.ptr);
}

fn void debug(String msg)
{
	if (logger) logger(DEBUG, msg.ptr);
}

fn void info(String msg)
{
	if (logger) logger(INFO, msg.ptr);
}

fn void warn(String msg)
{
	if (logger) logger(WARN, msg.ptr);
}

fn void error(String msg)
{
	if (logger) logger(ERROR, msg.ptr);
}