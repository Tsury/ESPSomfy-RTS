#include "WebLog.h"

WebLog webLog;

WebLog::WebLog() {
    mutex = xSemaphoreCreateMutex();
}

void WebLog::begin(unsigned long baud, uint32_t config, int8_t rxPin, int8_t txPin, bool invert, unsigned long timeout_ms, uint8_t rxfifo_full_thrhd) {
    #if defined(ARDUINO_USB_CDC_ON_BOOT) && ARDUINO_USB_CDC_ON_BOOT
    Serial.begin(baud);
    #else
    Serial.begin(baud, config, rxPin, txPin, invert, timeout_ms, rxfifo_full_thrhd);
    #endif
}

size_t WebLog::write(uint8_t c) {
    Serial.write(c);
    if(enabled) {
        if(c == '\n') {
            addToBuffer(currentLine);
            currentLine = "";
        } else if (c != '\r') {
            currentLine += (char)c;
        }
    }
    return 1;
}

size_t WebLog::write(const uint8_t *buffer, size_t size) {
    Serial.write(buffer, size);
    if(enabled) {
        for(size_t i=0; i<size; i++) {
            char c = (char)buffer[i];
            if(c == '\n') {
                addToBuffer(currentLine);
                currentLine = "";
            } else if (c != '\r') {
                currentLine += c;
            }
        }
    }
    return size;
}

int WebLog::available() {
    return Serial.available();
}

int WebLog::read() {
    return Serial.read();
}

int WebLog::peek() {
    return Serial.peek();
}

void WebLog::flush() {
    Serial.flush();
}

void WebLog::addToBuffer(String line) {
    if(line.length() == 0) return;
    
    struct tm timeinfo;
    char timeStr[30];
    if(getLocalTime(&timeinfo)) {
        strftime(timeStr, sizeof(timeStr), "%Y-%m-%d %H:%M:%S", &timeinfo);
    } else {
        snprintf(timeStr, sizeof(timeStr), "%lu", millis());
    }
    
    String logEntry = "[" + String(timeStr) + "] " + line;
    
    lock();
    buffer.push_back(logEntry);
    if(buffer.size() > maxLines) {
        buffer.pop_front();
    }
    unlock();
}

void WebLog::setEnabled(bool enabled) {
    this->enabled = enabled;
}

bool WebLog::isEnabled() {
    return enabled;
}

void WebLog::clear() {
    lock();
    buffer.clear();
    unlock();
}

String WebLog::getLog() {
    lock();
    String logs = "";
    for(const auto& line : buffer) {
        logs += line + "\n";
    }
    unlock();
    return logs;
}

const std::deque<String>& WebLog::getBuffer() {
    return buffer;
}

void WebLog::lock() {
    xSemaphoreTake(mutex, portMAX_DELAY);
}

void WebLog::unlock() {
    xSemaphoreGive(mutex);
}
