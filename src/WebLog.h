#ifndef weblog_h
#define weblog_h
#include <Arduino.h>
#include <deque>
#include <freertos/FreeRTOS.h>
#include <freertos/semphr.h>

class WebLog : public Stream {
    private:
        std::deque<String> buffer;
        String currentLine;
        bool enabled = false;
        size_t maxLines = 100;
        SemaphoreHandle_t mutex;
        void addToBuffer(String line);
    public:
        WebLog();
        void begin(unsigned long baud, uint32_t config = SERIAL_8N1, int8_t rxPin = -1, int8_t txPin = -1, bool invert = false, unsigned long timeout_ms = 20000UL, uint8_t rxfifo_full_thrhd = 112);
        size_t write(uint8_t c) override;
        size_t write(const uint8_t *buffer, size_t size) override;
        int available() override;
        int read() override;
        int peek() override;
        void flush() override;
        
        void setEnabled(bool enabled);
        bool isEnabled();
        void clear();
        String getLog();
        const std::deque<String>& getBuffer();
        void lock();
        void unlock();
};

extern WebLog webLog;

#endif
