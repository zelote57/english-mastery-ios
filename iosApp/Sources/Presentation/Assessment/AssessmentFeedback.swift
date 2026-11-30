import Foundation

enum AssessmentFeedback {
    static func make(skill: Skill, question: Question, answer: String) -> String {
        let rules: [String: String] = [
            "A1-01": "Elige el pronombre que corresponde a la persona o cosa de la oración.",
            "A1-02": "El verbo to be cambia según el sujeto: I am, you are, he is.",
            "A1-03": "Usa a o an para algo singular no específico y the para algo específico.",
            "A1-04": "El plural regular suele formarse con -s o -es.",
            "A1-05": "En presente simple, añade -s o -es al verbo con he, she o it.",
            "A2_INIT-01": "El pasado de los verbos regulares suele terminar en -ed.",
            "A2_INIT-02": "Los verbos irregulares tienen formas de pasado que debes aprender.",
            "A2_INIT-03": "Usa expresiones como yesterday o last week para situar una acción en el pasado.",
            "A2_INT-01": "Usa una forma de to be seguida de going to y el verbo base para expresar planes.",
            "A2_INT-02": "Usa will seguido del verbo base para expresar futuro.",
            "A2_INT-03": "Usa el comparativo para comparar dos elementos y el superlativo para destacar uno dentro de un grupo.",
            "A2_ADV-01": "Elige in, on o at según la expresión de lugar o tiempo.",
            "A2_ADV-02": "Elige el cuantificador según si el sustantivo es contable o incontable.",
            "A2_ADV-03": "Después de can y could usa el verbo base; have to también va seguido del verbo base.",
            "B1_INIT-01": "El present perfect se forma con have o has y el participio pasado.",
            "B1_INIT-02": "Usa for para una duración y since para el momento de inicio.",
            "B1_INIT-03": "El past continuous se forma con was o were y el verbo terminado en -ing.",
            "B1_INT-01": "El primer condicional expresa una posibilidad; el segundo plantea una situación hipotética.",
            "B1_INT-02": "La voz pasiva se forma con to be y el participio pasado.",
            "B1_INT-03": "Algunos verbos van seguidos de -ing y otros de to más infinitivo.",
            "B1_ADV-01": "En estilo indirecto, ajusta los tiempos y pronombres al comunicar lo que alguien dijo.",
            "B1_ADV-02": "Elige el verbo modal según expreses deducción, posibilidad o consejo.",
            "B1_ADV-03": "Un phrasal verb combina un verbo con una partícula y puede tener un significado propio.",
            "B2_INIT-01": "El tercer condicional habla de una situación pasada hipotética y su resultado.",
            "B2_INIT-02": "Elige el pronombre relativo adecuado y usa comas en las relativas explicativas.",
            "B2_INIT-03": "Wish e if only expresan deseos o situaciones que quisiéramos distintas.",
            "B2_ADV-01": "Conserva el significado original al transformar la frase con la palabra indicada.",
            "B2_ADV-02": "Una colocación combina palabras que suelen usarse juntas, como make a decision.",
            "B2_ADV-03": "Elige el conector según la relación entre las ideas, como contraste o consecuencia."
        ]
        let rule = QuestionFeedback.rule(for: question.id)
            ?? rules[skill.skillCode]
            ?? "Compara las palabras y su orden con la respuesta esperada."
        return """
        ### 💡 ¿Qué ocurrió?
        Tu respuesta no coincide con las respuestas reconocidas para esta pregunta. Una formulación distinta puede ser válida aunque todavía no esté incluida.

        ### 📘 Regla clave
        \(rule)

        ### 🔍 Ejemplos prácticos
        - Tu respuesta: \(answer)
        - Una respuesta aceptada: \(question.correctAnswer)
        """
    }
}
