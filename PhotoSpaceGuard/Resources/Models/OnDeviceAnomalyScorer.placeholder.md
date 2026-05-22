# OnDeviceAnomalyScorer Placeholder

This is a placeholder for a future Core ML model.

- 真實 anomaly / density / utility model 權重：未指定。
- 建議格式：`.mlmodel` compiled to `.mlmodelc` in the app bundle.
- 建議量化：float16 first, then evaluate 8-bit quantization if quality is acceptable.
- MVP uses `HeuristicScorer`, so the project remains buildable without weights.
- 若未來做模型下載，必須新增使用者同意、版本驗證、簽章檢查與回退策略。

